import Foundation
import SwiftUI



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

    private enum CodingKeys: String, CodingKey {
        case invertsTrackpadDirection
        case whiteModeEnabled
        case accentTheme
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
        case portraitKeyboardPosition
        case zoomWindowDurationSeconds
        case subtitleSaveFormat
        case showsTimeFrameWidget
        case showsSubtitlePreviewWidget
        case waveformVADEnabled
        case waveformVADNoiseSuppressionEnabled
        case waveformVADSelectionMode
        case waveformVADPresetLevel
        case waveformVADCustomSettings
        case enableMagnetSnapping
        case magnetSnappingStrengthStep
        case playheadSliceAction
        case showsSubtitleStartTime
        case showsSubtitleEndTime
        case subtitleTimeDisplayFormat
        case specialButtonPlacements
        case specialButtonKeyBindings
    }

    static let displayedTextSizeBaselineOffset = 2
    static let minimumDisplayedTextSizeStep = -5
    static let maximumDisplayedTextSizeStep = 5
    static let defaultTextSizeStep = -2
    static let minimumTextSizeStep = minimumDisplayedTextSizeStep - displayedTextSizeBaselineOffset
    // Keep the previous +4 stored value readable so existing users do not lose their actual text size.
    static let maximumTextSizeStep = 4
    static let maximumAdjustableTextSizeStep = maximumDisplayedTextSizeStep - displayedTextSizeBaselineOffset
    static let displayedMagnetSnappingStrengthBaselineOffset = 5
    static let minimumDisplayedMagnetSnappingStrengthStep = -10
    static let maximumDisplayedMagnetSnappingStrengthStep = 10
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
    static let minimumZoomWindowDurationSeconds: Double = 5
    static let maximumZoomWindowDurationSeconds: Double = 20
    static let defaultZoomWindowDurationSeconds: Double = 8
    static let zoomWindowDurationStepSeconds: Double = 1
    static let minimumMagnetSnappingStrengthStep = minimumDisplayedMagnetSnappingStrengthStep - displayedMagnetSnappingStrengthBaselineOffset
    static let maximumMagnetSnappingStrengthStep = 5
    static let defaultMagnetSnappingStrengthStep = 0
    nonisolated static let minimumVoiceInputMicrophoneGainDecibels: Double = -12
    nonisolated static let maximumVoiceInputMicrophoneGainDecibels: Double = 12
    static let voiceInputMicrophoneGainStepDecibels: Double = 1
    nonisolated static let defaultVoiceInputMicrophoneGainDecibels: Double = 0
    static let defaultWaveformVADEnabled = true
    static let defaultWaveformVADNoiseSuppressionEnabled = false
    static let defaultWaveformVADSelectionMode: WaveformVADSelectionMode = .preset
    static let defaultWaveformVADPresetLevel = WaveformVADSensitivitySettings.defaultPresetLevel
    static let defaultSpecialButtonPlacements: [SpecialButtonCatalog] = SpecialButtonCatalog.defaultPlacements
    static let defaultSpecialButtonKeyBindings: [SpecialButtonKeyBinding] = []

    var invertsTrackpadDirection = true
    var whiteModeEnabled: Bool { false }
    var accentTheme: EditorAccentTheme = .blue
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
    var portraitKeyboardPosition: PortraitKeyboardPosition = .belowTrackpad
    var zoomWindowDurationSeconds = defaultZoomWindowDurationSeconds
    var subtitleSaveFormat: SubtitleSaveFormat = .plain
    var showsTimeFrameWidget = true
    var showsSubtitlePreviewWidget = true
    var waveformVADEnabled = defaultWaveformVADEnabled
    var waveformVADNoiseSuppressionEnabled = defaultWaveformVADNoiseSuppressionEnabled
    var waveformVADSelectionMode: WaveformVADSelectionMode = defaultWaveformVADSelectionMode
    var waveformVADPresetLevel = defaultWaveformVADPresetLevel
    var waveformVADCustomSettings: WaveformVADSensitivitySettings = .default
    var enableMagnetSnapping = true
    var magnetSnappingStrengthStep = defaultMagnetSnappingStrengthStep
    var playheadSliceAction: TimelineSliceEditTarget = .clip
    var showsSubtitleStartTime = true
    var showsSubtitleEndTime = true
    var subtitleTimeDisplayFormat: SubtitleTimeDisplayFormat = .clock
    var specialButtonPlacements: [SpecialButtonCatalog] = defaultSpecialButtonPlacements
    var specialButtonKeyBindings: [SpecialButtonKeyBinding] = defaultSpecialButtonKeyBindings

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
        rawWaveformFloor: Double,
        rawWaveformHeightScale: Double,
        rawWaveformResolution: WaveformResolution,
        rawSilenceRemovalThreshold: Double,
        rawVoiceInputLocaleIdentifier: String?,
        rawDiamondHandlePosition: DiamondHandlePosition,
        rawTrackpadToolColumnSide: TrackpadToolColumnSide,
        rawPlaybackWidgetPosition: PlaybackWidgetPosition,
        rawPortraitKeyboardPosition: PortraitKeyboardPosition,
        rawZoomWindowDurationSeconds: Double,
        rawSubtitleSaveFormat: SubtitleSaveFormat,
        rawShowsTimeFrameWidget: Bool,
        rawShowsSubtitlePreviewWidget: Bool,
        rawWaveformVADEnabled: Bool,
        rawWaveformVADNoiseSuppressionEnabled: Bool,
        rawWaveformVADSelectionMode: WaveformVADSelectionMode,
        rawWaveformVADPresetLevel: Int,
        rawWaveformVADCustomSettings: WaveformVADSensitivitySettings,
        rawEnableMagnetSnapping: Bool,
        rawMagnetSnappingStrengthStep: Int,
        rawPlayheadSliceAction: TimelineSliceEditTarget,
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
        waveformFloor = Self.clampedWaveformFloor(rawWaveformFloor)
        waveformHeightScale = Self.clampedWaveformHeightScale(rawWaveformHeightScale)
        waveformResolution = rawWaveformResolution
        silenceRemovalThreshold = rawSilenceRemovalThreshold
        voiceInputLocaleIdentifier = Self.normalizedVoiceInputLocaleIdentifier(rawVoiceInputLocaleIdentifier)
        diamondHandlePosition = rawDiamondHandlePosition
        trackpadToolColumnSide = rawTrackpadToolColumnSide
        playbackWidgetPosition = rawPlaybackWidgetPosition
        portraitKeyboardPosition = rawPortraitKeyboardPosition
        zoomWindowDurationSeconds = Self.clampedZoomWindowDurationSeconds(rawZoomWindowDurationSeconds)
        subtitleSaveFormat = rawSubtitleSaveFormat
        showsTimeFrameWidget = rawShowsTimeFrameWidget
        showsSubtitlePreviewWidget = rawShowsSubtitlePreviewWidget
        waveformVADEnabled = rawWaveformVADEnabled
        waveformVADNoiseSuppressionEnabled = rawWaveformVADNoiseSuppressionEnabled
        waveformVADSelectionMode = rawWaveformVADSelectionMode
        waveformVADPresetLevel = Self.clampedWaveformVADPresetLevel(rawWaveformVADPresetLevel)
        waveformVADCustomSettings = rawWaveformVADCustomSettings.normalized
        enableMagnetSnapping = rawEnableMagnetSnapping
        magnetSnappingStrengthStep = Self.clampedMagnetSnappingStrengthStep(rawMagnetSnappingStrengthStep)
        playheadSliceAction = rawPlayheadSliceAction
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
        portraitKeyboardPosition: PortraitKeyboardPosition = .belowTrackpad,
        zoomWindowDurationSeconds: Double = defaultZoomWindowDurationSeconds,
        subtitleSaveFormat: SubtitleSaveFormat = .plain,
        showsTimeFrameWidget: Bool = true,
        showsSubtitlePreviewWidget: Bool = true,
        waveformVADEnabled: Bool = defaultWaveformVADEnabled,
        waveformVADNoiseSuppressionEnabled: Bool = defaultWaveformVADNoiseSuppressionEnabled,
        waveformVADSelectionMode: WaveformVADSelectionMode = defaultWaveformVADSelectionMode,
        waveformVADPresetLevel: Int = defaultWaveformVADPresetLevel,
        waveformVADCustomSettings: WaveformVADSensitivitySettings = .default,
        enableMagnetSnapping: Bool = true,
        magnetSnappingStrengthStep: Int = defaultMagnetSnappingStrengthStep,
        playheadSliceAction: TimelineSliceEditTarget = .clip,
        showsSubtitleStartTime: Bool = true,
        showsSubtitleEndTime: Bool = true,
        subtitleTimeDisplayFormat: SubtitleTimeDisplayFormat = .clock,
        specialButtonPlacements: [SpecialButtonCatalog] = defaultSpecialButtonPlacements,
        specialButtonKeyBindings: [SpecialButtonKeyBinding] = defaultSpecialButtonKeyBindings,
        accentTheme: EditorAccentTheme = .blue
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
            rawPortraitKeyboardPosition: portraitKeyboardPosition,
            rawZoomWindowDurationSeconds: zoomWindowDurationSeconds,
            rawSubtitleSaveFormat: subtitleSaveFormat,
            rawShowsTimeFrameWidget: showsTimeFrameWidget,
            rawShowsSubtitlePreviewWidget: showsSubtitlePreviewWidget,
            rawWaveformVADEnabled: waveformVADEnabled,
            rawWaveformVADNoiseSuppressionEnabled: waveformVADNoiseSuppressionEnabled,
            rawWaveformVADSelectionMode: waveformVADSelectionMode,
            rawWaveformVADPresetLevel: waveformVADPresetLevel,
            rawWaveformVADCustomSettings: waveformVADCustomSettings,
            rawEnableMagnetSnapping: enableMagnetSnapping,
            rawMagnetSnappingStrengthStep: magnetSnappingStrengthStep,
            rawPlayheadSliceAction: playheadSliceAction,
            rawShowsSubtitleStartTime: showsSubtitleStartTime,
            rawShowsSubtitleEndTime: showsSubtitleEndTime,
            rawSubtitleTimeDisplayFormat: subtitleTimeDisplayFormat,
            rawSpecialButtonPlacements: specialButtonPlacements,
            rawSpecialButtonKeyBindings: specialButtonKeyBindings,
            rawAccentTheme: accentTheme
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
            rawPortraitKeyboardPosition: portraitKeyboardPosition,
            rawZoomWindowDurationSeconds: zoomWindowDurationSeconds,
            rawSubtitleSaveFormat: subtitleSaveFormat,
            rawShowsTimeFrameWidget: showsTimeFrameWidget,
            rawShowsSubtitlePreviewWidget: showsSubtitlePreviewWidget,
            rawWaveformVADEnabled: waveformVADEnabled,
            rawWaveformVADNoiseSuppressionEnabled: waveformVADNoiseSuppressionEnabled,
            rawWaveformVADSelectionMode: waveformVADSelectionMode,
            rawWaveformVADPresetLevel: waveformVADPresetLevel,
            rawWaveformVADCustomSettings: waveformVADCustomSettings,
            rawEnableMagnetSnapping: enableMagnetSnapping,
            rawMagnetSnappingStrengthStep: magnetSnappingStrengthStep,
            rawPlayheadSliceAction: playheadSliceAction,
            rawShowsSubtitleStartTime: showsSubtitleStartTime,
            rawShowsSubtitleEndTime: showsSubtitleEndTime,
            rawSubtitleTimeDisplayFormat: subtitleTimeDisplayFormat,
            rawSpecialButtonPlacements: specialButtonPlacements,
            rawSpecialButtonKeyBindings: specialButtonKeyBindings,
            rawAccentTheme: accentTheme
        )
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
        EditorChromePalette(isWhiteModeEnabled: false, accentTheme: accentTheme)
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
        let adaptiveMaximum = AdaptiveResourceGovernor.shared.currentBudget
            .editorPresentationQuality
            .preferredWaveformResolution
        return Self.minimumWaveformResolution(
            Self.minimumWaveformResolution(waveformResolution, supportedMaximum),
            adaptiveMaximum
        )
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

    func updatingDisplayedMagnetSnappingStrengthStep(_ displayedStep: Int) -> EditorInterfaceSettings {
        var copy = self
        copy.magnetSnappingStrengthStep = Self.storedMagnetSnappingStrengthStep(forDisplayedStep: displayedStep)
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

    func updatingAccentTheme(_ theme: EditorAccentTheme) -> EditorInterfaceSettings {
        var copy = self
        copy.accentTheme = theme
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

    func updatingWaveformVADNoiseSuppressionEnabled(_ enabled: Bool) -> EditorInterfaceSettings {
        var copy = self
        copy.waveformVADNoiseSuppressionEnabled = enabled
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
        let portraitKeyboardPosition = try container.decodeIfPresent(PortraitKeyboardPosition.self, forKey: .portraitKeyboardPosition) ?? .belowTrackpad
        let zoomWindowDurationSeconds = try container.decodeIfPresent(Double.self, forKey: .zoomWindowDurationSeconds) ?? Self.defaultZoomWindowDurationSeconds
        let subtitleSaveFormat = try container.decodeIfPresent(SubtitleSaveFormat.self, forKey: .subtitleSaveFormat) ?? .plain
        let showsTimeFrameWidget = try container.decodeIfPresent(Bool.self, forKey: .showsTimeFrameWidget) ?? true
        let showsSubtitlePreviewWidget = try container.decodeIfPresent(Bool.self, forKey: .showsSubtitlePreviewWidget) ?? true
        let waveformVADEnabled = try container.decodeIfPresent(Bool.self, forKey: .waveformVADEnabled) ?? Self.defaultWaveformVADEnabled
        let waveformVADNoiseSuppressionEnabled = try container.decodeIfPresent(Bool.self, forKey: .waveformVADNoiseSuppressionEnabled) ?? Self.defaultWaveformVADNoiseSuppressionEnabled
        let waveformVADSelectionMode = try container.decodeIfPresent(WaveformVADSelectionMode.self, forKey: .waveformVADSelectionMode) ?? Self.defaultWaveformVADSelectionMode
        let waveformVADPresetLevel = try container.decodeIfPresent(Int.self, forKey: .waveformVADPresetLevel) ?? Self.defaultWaveformVADPresetLevel
        let waveformVADCustomSettings = try container.decodeIfPresent(WaveformVADSensitivitySettings.self, forKey: .waveformVADCustomSettings) ?? .default
        let enableMagnetSnapping = try container.decodeIfPresent(Bool.self, forKey: .enableMagnetSnapping) ?? true
        let magnetSnappingStrengthStep = try container.decodeIfPresent(Int.self, forKey: .magnetSnappingStrengthStep) ?? Self.defaultMagnetSnappingStrengthStep
        let playheadSliceAction = try container.decodeIfPresent(TimelineSliceEditTarget.self, forKey: .playheadSliceAction) ?? .clip
        let showsSubtitleStartTime = try container.decodeIfPresent(Bool.self, forKey: .showsSubtitleStartTime) ?? true
        let showsSubtitleEndTime = try container.decodeIfPresent(Bool.self, forKey: .showsSubtitleEndTime) ?? true
        let subtitleTimeDisplayFormat = try container.decodeIfPresent(SubtitleTimeDisplayFormat.self, forKey: .subtitleTimeDisplayFormat) ?? .clock
        let specialButtonPlacements = try container.decodeIfPresent([SpecialButtonCatalog].self, forKey: .specialButtonPlacements) ?? Self.defaultSpecialButtonPlacements
        let specialButtonKeyBindings = try container.decodeIfPresent([SpecialButtonKeyBinding].self, forKey: .specialButtonKeyBindings) ?? Self.defaultSpecialButtonKeyBindings
        let accentTheme = try container.decodeIfPresent(EditorAccentTheme.self, forKey: .accentTheme) ?? .blue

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
            rawPortraitKeyboardPosition: portraitKeyboardPosition,
            rawZoomWindowDurationSeconds: zoomWindowDurationSeconds,
            rawSubtitleSaveFormat: subtitleSaveFormat,
            rawShowsTimeFrameWidget: showsTimeFrameWidget,
            rawShowsSubtitlePreviewWidget: showsSubtitlePreviewWidget,
            rawWaveformVADEnabled: waveformVADEnabled,
            rawWaveformVADNoiseSuppressionEnabled: waveformVADNoiseSuppressionEnabled,
            rawWaveformVADSelectionMode: waveformVADSelectionMode,
            rawWaveformVADPresetLevel: waveformVADPresetLevel,
            rawWaveformVADCustomSettings: waveformVADCustomSettings,
            rawEnableMagnetSnapping: enableMagnetSnapping,
            rawMagnetSnappingStrengthStep: magnetSnappingStrengthStep,
            rawPlayheadSliceAction: playheadSliceAction,
            rawShowsSubtitleStartTime: showsSubtitleStartTime,
            rawShowsSubtitleEndTime: showsSubtitleEndTime,
            rawSubtitleTimeDisplayFormat: subtitleTimeDisplayFormat,
            rawSpecialButtonPlacements: specialButtonPlacements,
            rawSpecialButtonKeyBindings: specialButtonKeyBindings,
            rawAccentTheme: accentTheme
        )
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        let normalized = normalized
        try container.encode(normalized.invertsTrackpadDirection, forKey: .invertsTrackpadDirection)
        try container.encode(normalized.accentTheme, forKey: .accentTheme)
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
        try container.encode(normalized.playheadSliceAction, forKey: .playheadSliceAction)
        try container.encode(normalized.portraitKeyboardPosition, forKey: .portraitKeyboardPosition)
        try container.encode(normalized.zoomWindowDurationSeconds, forKey: .zoomWindowDurationSeconds)
        try container.encode(normalized.subtitleSaveFormat, forKey: .subtitleSaveFormat)
        try container.encode(normalized.showsTimeFrameWidget, forKey: .showsTimeFrameWidget)
        try container.encode(normalized.showsSubtitlePreviewWidget, forKey: .showsSubtitlePreviewWidget)
        try container.encode(normalized.waveformVADEnabled, forKey: .waveformVADEnabled)
        try container.encode(normalized.waveformVADNoiseSuppressionEnabled, forKey: .waveformVADNoiseSuppressionEnabled)
        try container.encode(normalized.waveformVADSelectionMode, forKey: .waveformVADSelectionMode)
        try container.encode(normalized.waveformVADPresetLevel, forKey: .waveformVADPresetLevel)
        try container.encode(normalized.waveformVADCustomSettings.normalized, forKey: .waveformVADCustomSettings)
        try container.encode(normalized.enableMagnetSnapping, forKey: .enableMagnetSnapping)
        try container.encode(normalized.magnetSnappingStrengthStep, forKey: .magnetSnappingStrengthStep)
        try container.encode(normalized.showsSubtitleStartTime, forKey: .showsSubtitleStartTime)
        try container.encode(normalized.showsSubtitleEndTime, forKey: .showsSubtitleEndTime)
        try container.encode(normalized.subtitleTimeDisplayFormat, forKey: .subtitleTimeDisplayFormat)
        try container.encode(normalized.specialButtonPlacements, forKey: .specialButtonPlacements)
        try container.encode(normalized.specialButtonKeyBindings, forKey: .specialButtonKeyBindings)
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
