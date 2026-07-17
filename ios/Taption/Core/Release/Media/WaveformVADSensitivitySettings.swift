import Foundation

nonisolated struct WaveformVADSensitivitySettings: Equatable, Codable, Sendable {
    nonisolated static let minimumPresetLevel = 0
    nonisolated static let maximumPresetLevel = 20
    nonisolated static let defaultPresetLevel = 10

    var mode: Int
    var frameDurationMilliseconds: Int
    var minimumSpeechDuration: TimeInterval
    var silenceHoldDuration: TimeInterval
    var leadingPadding: TimeInterval
    var trailingPadding: TimeInterval
    var mergeGapTolerance: TimeInterval
    var energyThreshold: Float
    var energyMinimumSpeechDuration: TimeInterval
    var energySilenceHoldDuration: TimeInterval
    var energyLeadingPadding: TimeInterval
    var energyTrailingPadding: TimeInterval
    var minimumIntersectionDuration: TimeInterval
    var dynamicNoiseMultiplier: Float
    var dynamicPeakFactor: Float

    nonisolated static func preset(level rawLevel: Int) -> WaveformVADSensitivitySettings {
        let level = min(max(rawLevel, minimumPresetLevel), maximumPresetLevel)
        let t = Double(level - minimumPresetLevel) / Double(maximumPresetLevel - minimumPresetLevel)

        return WaveformVADSensitivitySettings(
            mode: t < 0.25 ? 1 : (t < 0.6 ? 2 : 3),
            frameDurationMilliseconds: t < 0.35 ? 30 : (t < 0.75 ? 20 : 10),
            minimumSpeechDuration: interpolate(0.42, 0.05, t),
            silenceHoldDuration: interpolate(0.22, 0.015, t),
            leadingPadding: interpolate(0.005, 0.020, t),
            trailingPadding: interpolate(0.010, 0.050, t),
            mergeGapTolerance: interpolate(0.002, 0.020, t),
            energyThreshold: Float(interpolate(0.080, 0.010, t)),
            energyMinimumSpeechDuration: interpolate(0.20, 0.02, t),
            energySilenceHoldDuration: interpolate(0.01, 0.10, t),
            energyLeadingPadding: interpolate(0.0, 0.020, t),
            energyTrailingPadding: interpolate(0.0, 0.025, t),
            minimumIntersectionDuration: interpolate(0.10, 0.0, t),
            dynamicNoiseMultiplier: Float(interpolate(3.2, 1.0, t)),
            dynamicPeakFactor: Float(interpolate(0.36, 0.05, t))
        ).normalized
    }

    nonisolated static let `default` = preset(level: defaultPresetLevel)

    /// Inverse of `preset(level:)`. VAD tuning is one 0...20 preset (owner), but a
    /// `.taptionproj` stores only the resolved 15-field blob, never the level, so
    /// the level a project was saved with must be recovered by matching the blob
    /// against the 21 reachable points. Exact: `preset(level:)` is deterministic
    /// and every field survives the project's JSON round trip unchanged.
    ///
    /// `nil` means the blob is off-curve — it came from the retired custom path,
    /// which no preset can express.
    nonisolated static func presetLevel(matching settings: WaveformVADSensitivitySettings) -> Int? {
        let normalized = settings.normalized
        return (minimumPresetLevel...maximumPresetLevel).first { preset(level: $0) == normalized }
    }

    nonisolated var normalized: WaveformVADSensitivitySettings {
        WaveformVADSensitivitySettings(
            mode: min(max(mode, 0), 3),
            frameDurationMilliseconds: Self.allowedFrameDuration(frameDurationMilliseconds),
            minimumSpeechDuration: Self.clamp(minimumSpeechDuration, 0.05, 0.60),
            silenceHoldDuration: Self.clamp(silenceHoldDuration, 0.0, 0.40),
            leadingPadding: Self.clamp(leadingPadding, 0.0, 0.10),
            trailingPadding: Self.clamp(trailingPadding, 0.0, 0.10),
            mergeGapTolerance: Self.clamp(mergeGapTolerance, 0.0, 0.05),
            energyThreshold: Float(Self.clamp(Double(energyThreshold), 0.01, 0.20)),
            energyMinimumSpeechDuration: Self.clamp(energyMinimumSpeechDuration, 0.02, 0.40),
            energySilenceHoldDuration: Self.clamp(energySilenceHoldDuration, 0.0, 0.20),
            energyLeadingPadding: Self.clamp(energyLeadingPadding, 0.0, 0.05),
            energyTrailingPadding: Self.clamp(energyTrailingPadding, 0.0, 0.05),
            minimumIntersectionDuration: Self.clamp(minimumIntersectionDuration, 0.0, 0.20),
            dynamicNoiseMultiplier: Float(Self.clamp(Double(dynamicNoiseMultiplier), 1.0, 4.0)),
            dynamicPeakFactor: Float(Self.clamp(Double(dynamicPeakFactor), 0.05, 0.50))
        )
    }

    nonisolated var cacheKeyComponent: String {
        [
            String(mode),
            String(frameDurationMilliseconds),
            format(minimumSpeechDuration),
            format(silenceHoldDuration),
            format(leadingPadding),
            format(trailingPadding),
            format(mergeGapTolerance),
            format(Double(energyThreshold)),
            format(energyMinimumSpeechDuration),
            format(energySilenceHoldDuration),
            format(energyLeadingPadding),
            format(energyTrailingPadding),
            format(minimumIntersectionDuration),
            format(Double(dynamicNoiseMultiplier)),
            format(Double(dynamicPeakFactor))
        ].joined(separator: "|")
    }

    private nonisolated static func allowedFrameDuration(_ value: Int) -> Int {
        switch value {
        case 10, 20, 30:
            return value
        default:
            let allowed = [10, 20, 30]
            return allowed.min(by: { abs($0 - value) < abs($1 - value) }) ?? 20
        }
    }

    private nonisolated static func clamp(_ value: Double, _ minimum: Double, _ maximum: Double) -> Double {
        min(max(value.isFinite ? value : minimum, minimum), maximum)
    }

    private nonisolated static func interpolate(_ minimum: Double, _ maximum: Double, _ t: Double) -> Double {
        minimum + ((maximum - minimum) * t)
    }

    private nonisolated func format(_ value: Double) -> String {
        String(format: "%.4f", value)
    }
}
