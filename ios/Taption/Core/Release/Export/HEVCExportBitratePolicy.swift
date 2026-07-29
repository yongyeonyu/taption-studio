import Foundation

/// Semantic HEVC encode parameters for the AVAssetWriter export migration
/// (research audit P1 item #2). Decoupled from AVFoundation constants so the
/// numeric policy is pure and standalone-testable; `HEVCExportSettingsBuilder`
/// maps these to the actual `AVVideoCompressionPropertiesKey` /
/// `AVVideoColorPropertiesKey` dictionary.
public nonisolated struct HEVCEncodeParameters: Equatable, Sendable {
    public nonisolated enum Profile: String, Sendable { case main, main10 }
    public nonisolated enum ColorSpace: String, Sendable {
        case bt709          // SDR
        case bt2020PQ       // HDR10 (PQ)
        case bt2020HLG      // HLG
    }

    /// Rate-controlled target (AverageBitRate) — the size/quality control the
    /// preset path lacked. NOT the `Quality` property (HEVC HW ignores it).
    public let averageBitRateBitsPerSecond: Int
    public let profile: Profile
    public let colorSpace: ColorSpace
    public let expectedFrameRate: Int
    public let allowFrameReordering: Bool
    /// Force the `hvc1` sample entry (vs `hev1`) for QuickTime/Apple playback
    /// compatibility. (The AVAssetWriter mechanism for this is a Dex device
    /// verification point — see the migration doc.)
    public let usesHVC1: Bool
}

public nonisolated enum HEVCExportBitratePolicy {
    public nonisolated enum QualityTier: String, Sendable, CaseIterable {
        case high, balanced, compact
        /// Bits per pixel per frame — the HEVC rate heuristic.
        var bitsPerPixel: Double {
            switch self {
            case .high: return 0.10
            case .balanced: return 0.07
            case .compact: return 0.045
            }
        }
    }

    public nonisolated struct Tuning: Sendable {
        public var minBitsPerSecond: Int = 2_000_000
        public var maxBitsPerSecond: Int = 120_000_000
        public var roundingStep: Int = 100_000
        public init() {}
    }

    public static func parameters(
        width: Int,
        height: Int,
        fps: Double,
        tier: QualityTier,
        isHDR: Bool,
        hdrIsHLG: Bool = false,
        tuning: Tuning = Tuning()
    ) -> HEVCEncodeParameters {
        let safeWidth = max(2, width)
        let safeHeight = max(2, height)
        let safeFPS = (fps.isFinite && fps > 0) ? min(max(fps, 1), 240) : 30
        let effectiveTuning = sanitized(tuning)
        let raw = Double(safeWidth) * Double(safeHeight) * safeFPS * tier.bitsPerPixel
        let boundedRaw = min(
            max(raw, Double(effectiveTuning.minBitsPerSecond)),
            Double(effectiveTuning.maxBitsPerSecond)
        )
        let bitrate = roundToStep(
            Int(boundedRaw.rounded()),
            step: effectiveTuning.roundingStep
        )
        return HEVCEncodeParameters(
            averageBitRateBitsPerSecond: clamp(
                bitrate,
                min: effectiveTuning.minBitsPerSecond,
                max: effectiveTuning.maxBitsPerSecond
            ),
            profile: isHDR ? .main10 : .main,
            colorSpace: isHDR ? (hdrIsHLG ? .bt2020HLG : .bt2020PQ) : .bt709,
            expectedFrameRate: Int(safeFPS.rounded()),
            allowFrameReordering: true,
            usesHVC1: true
        )
    }

    static func clamp(_ value: Int, min lo: Int, max hi: Int) -> Int {
        Swift.min(Swift.max(value, lo), hi)
    }

    static func roundToStep(_ value: Int, step: Int) -> Int {
        guard step > 1 else { return value }
        let half = step / 2
        return ((value + half) / step) * step
    }

    private static func sanitized(_ tuning: Tuning) -> Tuning {
        let defaults = Tuning()
        guard tuning.minBitsPerSecond > 0,
              tuning.maxBitsPerSecond >= tuning.minBitsPerSecond,
              tuning.roundingStep > 0 else {
            return defaults
        }

        // Keep conversion and round-to-step arithmetic away from Int overflow,
        // even when a caller supplies untrusted imported tuning values.
        let arithmeticCeiling = Int.max / 4
        var result = tuning
        result.maxBitsPerSecond = min(result.maxBitsPerSecond, arithmeticCeiling)
        result.minBitsPerSecond = min(result.minBitsPerSecond, result.maxBitsPerSecond)
        result.roundingStep = min(result.roundingStep, result.maxBitsPerSecond)
        return result
    }
}
