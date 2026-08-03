import Foundation

@frozen
public enum FrameRoundingMode: Sendable {
    case floor
    case nearest
    case ceil
}

/// Exact rational representation of a media frame rate.
///
/// `numerator / denominator` is frames per second, while one frame is
/// `denominator / numerator` seconds. Media-framework values remain in the app
/// adapter so this deterministic kernel stays independent from CoreMedia.
public struct FrameTimeRate: Equatable, Hashable, Sendable {
    public let numerator: Int32
    public let denominator: Int32

    public init(numerator: Int32, denominator: Int32) {
        self.numerator = numerator
        self.denominator = denominator
    }

    public var framesPerSecond: Double {
        Double(numerator) / Double(denominator)
    }

    public var signature: String {
        "\(numerator)/\(denominator)"
    }
}

/// UI- and media-framework-free frame-domain conversion kernel.
///
/// Integer frames remain the source of truth. The app adapter owns `CMTime`
/// conversion while this package owns the exact rational arithmetic shared by
/// timeline, subtitle, waveform, playback and export callers.
public enum FrameTimeQuantizer {
    public static let defaultFPS: Double = 30

    private static let minimumFPS: Double = 1
    private static let maximumFPS: Double = 240
    private static let decimalRateScale: Int64 = 1_000_000
    private static let canonicalRates: [(
        value: Double,
        numerator: Int32,
        denominator: Int32
    )] = [
        (24_000.0 / 1_001.0, 24_000, 1_001),
        (30_000.0 / 1_001.0, 30_000, 1_001),
        (48_000.0 / 1_001.0, 48_000, 1_001),
        (60_000.0 / 1_001.0, 60_000, 1_001),
        (120_000.0 / 1_001.0, 120_000, 1_001)
    ]

    public static func rate(for fps: Double) -> FrameTimeRate {
        let normalizedInput = normalizedInputFPS(fps)
        let roundedInteger = normalizedInput.rounded()
        if abs(normalizedInput - roundedInteger) <= max(0.000_001, normalizedInput * 0.000_002) {
            return FrameTimeRate(
                numerator: Int32(clamping: Int64(roundedInteger)),
                denominator: 1
            )
        }

        if let canonical = canonicalRates.first(where: {
            abs(normalizedInput - $0.value) <= max(0.000_001, $0.value * 0.000_002)
        }) {
            return FrameTimeRate(
                numerator: canonical.numerator,
                denominator: canonical.denominator
            )
        }

        let scaledNumerator = max(
            1,
            Int64((normalizedInput * Double(decimalRateScale)).rounded())
        )
        let divisor = greatestCommonDivisor(scaledNumerator, decimalRateScale)
        return FrameTimeRate(
            numerator: Int32(clamping: scaledNumerator / divisor),
            denominator: Int32(clamping: decimalRateScale / divisor)
        )
    }

    public static func normalizeFPS(_ fps: Double) -> Double {
        rate(for: fps).framesPerSecond
    }

    public static func rateSignature(fps: Double) -> String {
        rate(for: fps).signature
    }

    public static func rateCacheKey(fps: Double) -> Int {
        let resolvedRate = rate(for: fps)
        let packed = (Int64(resolvedRate.numerator) << 32)
            ^ Int64(UInt32(bitPattern: resolvedRate.denominator))
        return Int(truncatingIfNeeded: packed)
    }

    public static func frame(
        for time: TimeInterval,
        fps: Double,
        mode: FrameRoundingMode = .nearest
    ) -> Int {
        frame(for: time, rate: rate(for: fps), mode: mode)
    }

    public static func frame(
        for time: TimeInterval,
        rate: FrameTimeRate,
        mode: FrameRoundingMode = .nearest
    ) -> Int {
        guard time.isFinite, time > 0 else { return 0 }
        let frameValue = time
            * Double(rate.numerator)
            / Double(rate.denominator)
        return roundedFrame(frameValue, mode: mode)
    }

    public static func quantizedFrameValue(
        _ frameValue: Double,
        mode: FrameRoundingMode = .nearest
    ) -> Double {
        guard frameValue.isFinite else { return 0 }
        return Double(roundedFrame(frameValue, mode: mode))
    }

    public static func continuousFrameValue(
        for time: TimeInterval,
        fps: Double
    ) -> Double {
        guard time.isFinite, time > 0 else { return 0 }
        let resolvedRate = rate(for: fps)
        return time
            * Double(resolvedRate.numerator)
            / Double(resolvedRate.denominator)
    }

    public static func time(for frame: Int, fps: Double) -> TimeInterval {
        time(for: frame, rate: rate(for: fps))
    }

    public static func time(for frame: Int, rate: FrameTimeRate) -> TimeInterval {
        let resolvedFrame = max(0, frame)
        guard resolvedFrame > 0 else { return 0 }
        return Double(resolvedFrame)
            * Double(rate.denominator)
            / Double(rate.numerator)
    }

    public static func time(forFrameCount frameCount: Double, fps: Double) -> TimeInterval {
        guard frameCount.isFinite, frameCount > 0 else { return 0 }
        let resolvedRate = rate(for: fps)
        return frameCount
            * Double(resolvedRate.denominator)
            / Double(resolvedRate.numerator)
    }

    public static func frameCount(
        duration: TimeInterval,
        fps: Double,
        mode: FrameRoundingMode = .nearest
    ) -> Int {
        frame(for: duration, fps: fps, mode: mode)
    }

    public static func clampedFrame(_ frame: Int, totalFrames: Int) -> Int {
        min(max(0, frame), max(0, totalFrames))
    }

    public static func frame(
        forNormalizedPosition position: Double,
        totalFrames: Int,
        mode: FrameRoundingMode = .nearest
    ) -> Int {
        guard position.isFinite, totalFrames > 0 else { return 0 }
        return clampedFrame(
            roundedFrame(min(max(position, 0), 1) * Double(totalFrames), mode: mode),
            totalFrames: totalFrames
        )
    }

    public static func snappedTime(
        _ time: TimeInterval,
        fps: Double,
        mode: FrameRoundingMode = .nearest
    ) -> TimeInterval {
        self.time(for: frame(for: time, fps: fps, mode: mode), fps: fps)
    }

    public static func frameAlignedDuration(
        _ duration: TimeInterval,
        fps: Double,
        mode: FrameRoundingMode = .nearest
    ) -> TimeInterval {
        time(for: frameCount(duration: duration, fps: fps, mode: mode), fps: fps)
    }

    public static func frameDurationSeconds(fps: Double) -> TimeInterval {
        time(for: 1, fps: fps)
    }

    public static func unitsPerFrame(
        timescale: Int64,
        fps: Double,
        mode: FrameRoundingMode = .nearest
    ) -> Int {
        guard timescale > 0 else { return 0 }
        let resolvedRate = rate(for: fps)
        let rawValue = Double(timescale)
            * Double(resolvedRate.denominator)
            / Double(resolvedRate.numerator)
        return roundedFrame(rawValue, mode: mode)
    }

    public static func clockText(frame: Int, fps: Double) -> String {
        let resolvedFrame = max(0, frame)
        let resolvedRate = rate(for: fps)
        let (scaledFrame, overflow) = Int64(resolvedFrame).multipliedReportingOverflow(
            by: Int64(resolvedRate.denominator)
        )
        let totalSeconds: Int
        if overflow {
            totalSeconds = max(0, Int(time(for: resolvedFrame, fps: fps).rounded(.down)))
        } else {
            totalSeconds = max(0, Int(scaledFrame / Int64(resolvedRate.numerator)))
        }
        let hours = totalSeconds / 3_600
        let minutes = (totalSeconds % 3_600) / 60
        let seconds = totalSeconds % 60
        if hours > 0 {
            return String(format: "%02d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%02d:%02d", minutes, seconds)
    }

    public static func durationText(
        frameCount: Int,
        fps: Double,
        decimalPlaces: Int
    ) -> String {
        let precision = min(max(decimalPlaces, 0), 6)
        return String(
            format: "%.\(precision)fs",
            time(for: max(0, frameCount), fps: fps)
        )
    }

    private static func normalizedInputFPS(_ fps: Double) -> Double {
        guard fps.isFinite, fps > 0 else { return defaultFPS }
        return min(max(fps, minimumFPS), maximumFPS)
    }

    private static func roundedFrame(
        _ value: Double,
        mode: FrameRoundingMode
    ) -> Int {
        guard value.isFinite, value > 0 else { return 0 }
        let tolerance = max(
            0.000_000_001,
            min(0.000_1, abs(value) * Double.ulpOfOne * 16)
        )
        let rounded: Double
        switch mode {
        case .floor:
            rounded = Foundation.floor(value + tolerance)
        case .nearest:
            rounded = value.rounded(.toNearestOrAwayFromZero)
        case .ceil:
            rounded = Foundation.ceil(value - tolerance)
        }
        if rounded >= Double(Int.max) { return Int.max }
        return max(0, Int(rounded))
    }

    private static func greatestCommonDivisor(_ lhs: Int64, _ rhs: Int64) -> Int64 {
        var a = abs(lhs)
        var b = abs(rhs)
        while b != 0 {
            let remainder = a % b
            a = b
            b = remainder
        }
        return max(1, a)
    }
}
