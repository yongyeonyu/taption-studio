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

    enum DiamondHandlePosition: String, CaseIterable, Codable, Sendable {
        case above
        case below
    }

    private enum CodingKeys: String, CodingKey {
        case invertsTrackpadDirection
        case whiteModeEnabled
        case textSizeStep
        case recordingQuality
        case recordingFormat
        case silenceRemovalThreshold
        case voiceInputLocaleIdentifier
        case diamondHandlePosition
    }

    static let minimumTextSizeStep = -4
    static let maximumTextSizeStep = 4
    static let minimumSilenceRemovalThreshold: Double = 0.1
    static let maximumSilenceRemovalThreshold: Double = 2.0
    static let defaultSilenceRemovalThreshold: Double = 0.2

    var invertsTrackpadDirection = false
    var whiteModeEnabled = false
    var textSizeStep = 0
    var recordingQuality: RecordingQuality = .standard
    var recordingFormat: RecordingFormat = .m4a
    var silenceRemovalThreshold: Double = defaultSilenceRemovalThreshold
    var voiceInputLocaleIdentifier: String?
    var diamondHandlePosition: DiamondHandlePosition = .above

    private init(
        rawInvertsTrackpadDirection: Bool,
        rawWhiteModeEnabled: Bool,
        rawTextSizeStep: Int,
        rawRecordingQuality: RecordingQuality,
        rawRecordingFormat: RecordingFormat,
        rawSilenceRemovalThreshold: Double,
        rawVoiceInputLocaleIdentifier: String?,
        rawDiamondHandlePosition: DiamondHandlePosition
    ) {
        invertsTrackpadDirection = rawInvertsTrackpadDirection
        whiteModeEnabled = rawWhiteModeEnabled
        textSizeStep = rawTextSizeStep
        recordingQuality = rawRecordingQuality
        recordingFormat = rawRecordingFormat
        silenceRemovalThreshold = rawSilenceRemovalThreshold
        voiceInputLocaleIdentifier = Self.normalizedVoiceInputLocaleIdentifier(rawVoiceInputLocaleIdentifier)
        diamondHandlePosition = rawDiamondHandlePosition
    }

    init(
        invertsTrackpadDirection: Bool = false,
        whiteModeEnabled: Bool = false,
        textSizeStep: Int = 0,
        recordingQuality: RecordingQuality = .standard,
        recordingFormat: RecordingFormat = .m4a,
        silenceRemovalThreshold: Double = defaultSilenceRemovalThreshold,
        voiceInputLocaleIdentifier: String? = nil,
        diamondHandlePosition: DiamondHandlePosition = .above
    ) {
        self = EditorInterfaceSettings(
            rawInvertsTrackpadDirection: invertsTrackpadDirection,
            rawWhiteModeEnabled: whiteModeEnabled,
            rawTextSizeStep: min(max(textSizeStep, Self.minimumTextSizeStep), Self.maximumTextSizeStep),
            rawRecordingQuality: recordingQuality,
            rawRecordingFormat: recordingFormat,
            rawSilenceRemovalThreshold: Self.clampedSilenceRemovalThreshold(silenceRemovalThreshold),
            rawVoiceInputLocaleIdentifier: voiceInputLocaleIdentifier,
            rawDiamondHandlePosition: diamondHandlePosition
        )
    }

    var normalized: EditorInterfaceSettings {
        EditorInterfaceSettings(
            rawInvertsTrackpadDirection: invertsTrackpadDirection,
            rawWhiteModeEnabled: whiteModeEnabled,
            rawTextSizeStep: min(max(textSizeStep, Self.minimumTextSizeStep), Self.maximumTextSizeStep),
            rawRecordingQuality: recordingQuality,
            rawRecordingFormat: recordingFormat,
            rawSilenceRemovalThreshold: Self.clampedSilenceRemovalThreshold(silenceRemovalThreshold),
            rawVoiceInputLocaleIdentifier: voiceInputLocaleIdentifier,
            rawDiamondHandlePosition: diamondHandlePosition
        )
    }

    var textScaleFactor: CGFloat {
        let scale = 1 + CGFloat(textSizeStep) * 0.05
        return min(1.2, max(0.8, scale))
    }

    var palette: EditorChromePalette {
        EditorChromePalette(isWhiteModeEnabled: whiteModeEnabled)
    }

    func toggledTrackpadDirection() -> EditorInterfaceSettings {
        var copy = self
        copy.invertsTrackpadDirection.toggle()
        return copy.normalized
    }

    func toggledWhiteMode() -> EditorInterfaceSettings {
        var copy = self
        copy.whiteModeEnabled.toggle()
        return copy.normalized
    }

    func steppingTextSize(_ delta: Int) -> EditorInterfaceSettings {
        var copy = self
        copy.textSizeStep += delta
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

    func steppingSilenceRemovalThreshold(_ delta: Double) -> EditorInterfaceSettings {
        var copy = self
        copy.silenceRemovalThreshold += delta
        return copy.normalized
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let invertsTrackpadDirection = try container.decodeIfPresent(Bool.self, forKey: .invertsTrackpadDirection) ?? false
        let whiteModeEnabled = try container.decodeIfPresent(Bool.self, forKey: .whiteModeEnabled) ?? false
        let textSizeStep = try container.decodeIfPresent(Int.self, forKey: .textSizeStep) ?? 0
        let recordingQuality = try container.decodeIfPresent(RecordingQuality.self, forKey: .recordingQuality) ?? .standard
        let recordingFormat = try container.decodeIfPresent(RecordingFormat.self, forKey: .recordingFormat) ?? .m4a
        let silenceRemovalThreshold = try container.decodeIfPresent(Double.self, forKey: .silenceRemovalThreshold) ?? Self.defaultSilenceRemovalThreshold
        let voiceInputLocaleIdentifier = try container.decodeIfPresent(String.self, forKey: .voiceInputLocaleIdentifier)
        let diamondHandlePosition = try container.decodeIfPresent(DiamondHandlePosition.self, forKey: .diamondHandlePosition) ?? .above

        self = EditorInterfaceSettings(
            rawInvertsTrackpadDirection: invertsTrackpadDirection,
            rawWhiteModeEnabled: whiteModeEnabled,
            rawTextSizeStep: min(max(textSizeStep, Self.minimumTextSizeStep), Self.maximumTextSizeStep),
            rawRecordingQuality: recordingQuality,
            rawRecordingFormat: recordingFormat,
            rawSilenceRemovalThreshold: Self.clampedSilenceRemovalThreshold(silenceRemovalThreshold),
            rawVoiceInputLocaleIdentifier: voiceInputLocaleIdentifier,
            rawDiamondHandlePosition: diamondHandlePosition
        )
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        let normalized = normalized
        try container.encode(normalized.invertsTrackpadDirection, forKey: .invertsTrackpadDirection)
        try container.encode(normalized.whiteModeEnabled, forKey: .whiteModeEnabled)
        try container.encode(normalized.textSizeStep, forKey: .textSizeStep)
        try container.encode(normalized.recordingQuality, forKey: .recordingQuality)
        try container.encode(normalized.recordingFormat, forKey: .recordingFormat)
        try container.encode(normalized.silenceRemovalThreshold, forKey: .silenceRemovalThreshold)
        try container.encodeIfPresent(normalized.voiceInputLocaleIdentifier, forKey: .voiceInputLocaleIdentifier)
        try container.encode(normalized.diamondHandlePosition, forKey: .diamondHandlePosition)
    }

    private static func normalizedVoiceInputLocaleIdentifier(_ localeIdentifier: String?) -> String? {
        guard let localeIdentifier else { return nil }
        let trimmed = localeIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private nonisolated static func clampedSilenceRemovalThreshold(_ value: Double) -> Double {
        let resolved = value.isFinite ? value : defaultSilenceRemovalThreshold
        return min(max(resolved, minimumSilenceRemovalThreshold), maximumSilenceRemovalThreshold)
    }
}

struct EditorChromePalette {
    let isWhiteModeEnabled: Bool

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
        isWhiteModeEnabled
            ? Color.cyan.opacity(0.34)
            : Color.cyan.opacity(0.74)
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
        isWhiteModeEnabled
            ? Color.cyan.opacity(0.12)
            : Color.cyan.opacity(0.10)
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
        isWhiteModeEnabled
            ? Color.black.opacity(0.06)
            : Color.black.opacity(0.28)
    }
}

enum EditorTextScaleMetrics {
    static let editorBaseFontSize: CGFloat = 16
    static let timelineBaseFontSize: CGFloat = 15

    static func editorFontSize(for settings: EditorInterfaceSettings) -> CGFloat {
        editorBaseFontSize * settings.textScaleFactor
    }

    static func timelineFontSize(for settings: EditorInterfaceSettings) -> CGFloat {
        timelineBaseFontSize * settings.textScaleFactor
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
