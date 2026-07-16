import Foundation

/// Script-aware estimate of how long text takes to speak. Latin and CJK glyphs
/// carry very different information density, so they are counted at different
/// characters-per-second. The estimate is a *prior*; the real duration comes
/// from measured synthesis (N13), but N8 needs an estimate up front to pick a
/// rate before rendering.
public nonisolated struct TTSDurationEstimator: Equatable, Sendable {
    /// Characters per second for Latin/space-delimited scripts at the default rate.
    public var latinCharactersPerSecond: Double
    /// Characters per second for CJK scripts at the default rate.
    public var cjkCharactersPerSecond: Double

    public init(latinCharactersPerSecond: Double = 14, cjkCharactersPerSecond: Double = 6) {
        self.latinCharactersPerSecond = max(1, latinCharactersPerSecond)
        self.cjkCharactersPerSecond = max(1, cjkCharactersPerSecond)
    }

    private static func isCJK(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x1100...0x11FF, // Hangul Jamo
             0x3040...0x30FF, // Hiragana + Katakana
             0x3130...0x318F, // Hangul Compatibility Jamo
             0x3400...0x4DBF, // CJK Extension A
             0x4E00...0x9FFF, // CJK Unified Ideographs
             0xAC00...0xD7AF, // Hangul Syllables
             0xF900...0xFAFF: // CJK Compatibility Ideographs
            return true
        default:
            return false
        }
    }

    /// Estimated seconds to speak `text` at `rate` (AVSpeechUtterance convention:
    /// higher rate → faster → shorter).
    public func estimatedDuration(text: String, rate: Float = TTSSynthesisRequest.defaultRate) -> TimeInterval {
        var latinCount = 0.0
        var cjkCount = 0.0
        for scalar in text.unicodeScalars where !CharacterSet.whitespacesAndNewlines.contains(scalar) {
            if Self.isCJK(scalar) { cjkCount += 1 } else { latinCount += 1 }
        }
        let atDefault = latinCount / latinCharactersPerSecond + cjkCount / cjkCharactersPerSecond
        let safeRate = Double(max(rate, 0.05))
        return atDefault * Double(TTSSynthesisRequest.defaultRate) / safeRate
    }
}

/// N8 — fit a subtitle's synthesized speech into its on-screen duration by
/// adjusting rate, within a natural-sounding band. If the text cannot fit even
/// at the fastest allowed rate, the fit is flagged so the editor can mark the
/// row red and prompt the user to shorten it.
public nonisolated struct TTSRateFitter: Equatable, Sendable {
    /// Slowest acceptable rate (keeps speech from dragging unnaturally).
    public var minRate: Float
    /// Fastest acceptable rate (keeps speech intelligible).
    public var maxRate: Float
    public var estimator: TTSDurationEstimator

    public init(
        minRate: Float = 0.40,
        maxRate: Float = 0.62,
        estimator: TTSDurationEstimator = TTSDurationEstimator()
    ) {
        self.minRate = minRate
        self.maxRate = maxRate
        self.estimator = estimator
    }

    public struct Fit: Equatable, Sendable {
        /// The rate to synthesize at (always within [minRate, maxRate]).
        public let rate: Float
        /// Projected speech duration at `rate`.
        public let projectedDuration: TimeInterval
        /// The subtitle's available duration.
        public let targetDuration: TimeInterval
        /// True when even `maxRate` still overruns the target — the editor should
        /// mark this row red (N8 "초과 시 빨간 표시").
        public let overflowsLimit: Bool
        /// Seconds the projected speech overruns the target (0 when it fits).
        public let overflowSeconds: TimeInterval

        public init(
            rate: Float,
            projectedDuration: TimeInterval,
            targetDuration: TimeInterval,
            overflowsLimit: Bool,
            overflowSeconds: TimeInterval
        ) {
            self.rate = rate
            self.projectedDuration = projectedDuration
            self.targetDuration = targetDuration
            self.overflowsLimit = overflowsLimit
            self.overflowSeconds = overflowSeconds
        }
    }

    /// Fit `text` into `targetDuration` seconds.
    public func fit(text: String, targetDuration: TimeInterval) -> Fit {
        let target = max(0, targetDuration)
        let baseline = estimator.estimatedDuration(text: text, rate: TTSSynthesisRequest.defaultRate)

        // Empty text or zero target: nothing to fit, use the default rate.
        guard baseline > 0, target > 0 else {
            return Fit(
                rate: TTSSynthesisRequest.defaultRate,
                projectedDuration: baseline,
                targetDuration: target,
                overflowsLimit: baseline > target && target > 0,
                overflowSeconds: max(0, baseline - target)
            )
        }

        // duration(rate) = baseline * defaultRate / rate  ⇒  rate = baseline * defaultRate / target
        let requiredRate = Float(baseline * Double(TTSSynthesisRequest.defaultRate) / target)
        let chosenRate = TTSMath.clamp(requiredRate, to: minRate...maxRate)
        let projected = estimator.estimatedDuration(text: text, rate: chosenRate)
        let overflow = projected - target
        // Only an overflow that survives the fastest allowed rate is "red".
        let overflows = requiredRate > maxRate && overflow > Self.overflowTolerance

        return Fit(
            rate: chosenRate,
            projectedDuration: projected,
            targetDuration: target,
            overflowsLimit: overflows,
            overflowSeconds: max(0, overflow)
        )
    }

    /// Sub-frame overruns (< ~1 frame at 30fps) aren't worth flagging.
    private static let overflowTolerance: TimeInterval = 1.0 / 30.0
}
