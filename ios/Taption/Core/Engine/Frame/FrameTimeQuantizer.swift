import AVFoundation
import Foundation

nonisolated enum FrameRoundingMode: Sendable {
    case floor
    case nearest
    case ceil
}

/// Exact rational representation of a media frame rate.
///
/// `numerator / denominator` is frames per second, while one frame is
/// `denominator / numerator` seconds. Keeping both values avoids cumulative
/// floating-point drift for NTSC rates and long timelines.
nonisolated struct FrameTimeRate: Equatable, Hashable, Sendable {
    let numerator: Int32
    let denominator: Int32

    var framesPerSecond: Double {
        Double(numerator) / Double(denominator)
    }

    var frameDuration: CMTime {
        CMTime(value: Int64(denominator), timescale: numerator)
    }

    var signature: String {
        "\(numerator)/\(denominator)"
    }
}

/// Canonical conversion boundary for every media-timeline time in Taption.
///
/// Integer frames are the source of truth. Video, subtitle, waveform, VAD,
/// playback, scrub and media-clock display code must enter or leave seconds and
/// `CMTime` through this type. Decoder/audio sample PTS stays sample-accurate,
/// but its validated seconds extraction also passes through this type before it
/// is mapped onto the video frame grid.
nonisolated enum FrameTimeQuantizer {
    static let defaultFPS: Double = 30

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

    /// Resolves common fractional rates exactly and preserves uncommon rates as
    /// reduced millionth-resolution rational values.
    static func rate(for fps: Double) -> FrameTimeRate {
        let normalizedInput = normalizedInputFPS(fps)

        // Integer frame rates dominate editor interaction. Resolve that exact
        // case before scanning fractional NTSC aliases; none of those aliases
        // can fall inside the integer tolerance below.
        let roundedInteger = normalizedInput.rounded()
        if abs(normalizedInput - roundedInteger) <= max(0.000_001, normalizedInput * 0.000_002) {
            return FrameTimeRate(
                numerator: Int32(clamping: Int64(roundedInteger)),
                denominator: 1
            )
        }

        if let canonical = Self.canonicalRates.first(where: {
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

    static func normalizeFPS(_ fps: Double) -> Double {
        rate(for: fps).framesPerSecond
    }

    static func rateSignature(fps: Double) -> String {
        rate(for: fps).signature
    }

    static func rateCacheKey(fps: Double) -> Int {
        let resolvedRate = rate(for: fps)
        let packed = (Int64(resolvedRate.numerator) << 32)
            ^ Int64(UInt32(bitPattern: resolvedRate.denominator))
        return Int(truncatingIfNeeded: packed)
    }

    static func frame(
        for time: TimeInterval,
        fps: Double,
        mode: FrameRoundingMode = .nearest
    ) -> Int {
        frame(for: time, rate: rate(for: fps), mode: mode)
    }

    /// Dense timeline projections resolve the exact rate once, then quantize
    /// every caption edge with it. This preserves the identical rational math
    /// while avoiding two canonical-rate searches per subtitle.
    static func frame(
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

    /// Converts a rational `CMTime` to a frame without first reducing it to a
    /// floating-point second value.
    static func frame(
        for time: CMTime,
        fps: Double,
        mode: FrameRoundingMode = .nearest
    ) -> Int {
        guard time.isValid,
              time.isNumeric,
              time.value > 0,
              time.timescale > 0 else {
            return 0
        }

        let resolvedRate = rate(for: fps)
        let (numerator, numeratorOverflow) = time.value.multipliedReportingOverflow(
            by: Int64(resolvedRate.numerator)
        )
        let (denominator, denominatorOverflow) = Int64(time.timescale).multipliedReportingOverflow(
            by: Int64(resolvedRate.denominator)
        )
        guard !numeratorOverflow, !denominatorOverflow, denominator > 0 else {
            return frame(for: seconds(from: time), fps: fps, mode: mode)
        }
        return roundedPositiveRational(
            numerator: numerator,
            denominator: denominator,
            mode: mode
        )
    }

    /// Quantizes an already frame-domain value without converting it through
    /// seconds. Retained for frame geometry, tests and import paths that have
    /// already performed their time-to-frame mapping.
    static func quantizedFrameValue(
        _ frameValue: Double,
        mode: FrameRoundingMode = .nearest
    ) -> Double {
        guard frameValue.isFinite else { return 0 }
        return Double(roundedFrame(frameValue, mode: mode))
    }

    /// Fractional frame coordinate for interpolation/layout only. Model writes
    /// must use `frame(for:fps:mode:)`.
    static func continuousFrameValue(
        for time: TimeInterval,
        fps: Double
    ) -> Double {
        guard time.isFinite, time > 0 else { return 0 }
        let resolvedRate = rate(for: fps)
        return time
            * Double(resolvedRate.numerator)
            / Double(resolvedRate.denominator)
    }

    static func time(for frame: Int, fps: Double) -> TimeInterval {
        time(for: frame, rate: rate(for: fps))
    }

    /// Reuses a caller-resolved exact rational rate for dense frame-to-time
    /// projection. Timeline row construction can create one synthetic silence
    /// row between every pair of captions, so resolving the same FPS twice per
    /// row is avoidable cold-cache work.
    static func time(for frame: Int, rate: FrameTimeRate) -> TimeInterval {
        let resolvedFrame = max(0, frame)
        guard resolvedFrame > 0 else { return 0 }
        return Double(resolvedFrame)
            * Double(rate.denominator)
            / Double(rate.numerator)
    }

    /// Supports subframe durations used only for tolerances. Canonical timeline
    /// positions remain integer-frame based.
    static func time(forFrameCount frameCount: Double, fps: Double) -> TimeInterval {
        guard frameCount.isFinite, frameCount > 0 else { return 0 }
        let resolvedRate = rate(for: fps)
        return frameCount
            * Double(resolvedRate.denominator)
            / Double(resolvedRate.numerator)
    }

    static func cmTime(for frame: Int, fps: Double) -> CMTime {
        let resolvedFrame = max(0, frame)
        let resolvedRate = rate(for: fps)
        let (value, overflow) = Int64(resolvedFrame).multipliedReportingOverflow(
            by: Int64(resolvedRate.denominator)
        )
        guard !overflow else {
            return cmTime(
                seconds: time(for: resolvedFrame, fps: fps),
                preferredTimescale: resolvedRate.numerator
            )
        }
        return CMTime(value: value, timescale: resolvedRate.numerator)
    }

    static func cmTime(
        for time: TimeInterval,
        fps: Double,
        mode: FrameRoundingMode = .nearest
    ) -> CMTime {
        cmTime(for: frame(for: time, fps: fps, mode: mode), fps: fps)
    }

    /// Validated, non-quantizing conversion for raw audio/decoder PTS and
    /// tolerances that intentionally do not represent a video-frame boundary.
    static func cmTime(
        seconds: TimeInterval,
        preferredTimescale: CMTimeScale = 600
    ) -> CMTime {
        guard seconds.isFinite else { return .zero }
        return CMTime(
            seconds: seconds,
            preferredTimescale: max(1, preferredTimescale)
        )
    }

    /// Validated extraction for raw media PTS. Frame alignment happens when the
    /// returned value enters `frame(for:fps:mode:)`.
    static func seconds(from time: CMTime) -> TimeInterval {
        guard time.isValid, time.isNumeric else { return 0 }
        let value = CMTimeGetSeconds(time)
        return value.isFinite ? value : 0
    }

    static func frameCount(
        duration: TimeInterval,
        fps: Double,
        mode: FrameRoundingMode = .nearest
    ) -> Int {
        frame(for: duration, fps: fps, mode: mode)
    }

    static func frameCount(
        duration: CMTime,
        fps: Double,
        mode: FrameRoundingMode = .nearest
    ) -> Int {
        frame(for: duration, fps: fps, mode: mode)
    }

    static func clampedFrame(_ frame: Int, totalFrames: Int) -> Int {
        min(max(0, frame), max(0, totalFrames))
    }

    static func frame(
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

    static func snappedTime(
        _ time: TimeInterval,
        fps: Double,
        mode: FrameRoundingMode = .nearest
    ) -> TimeInterval {
        self.time(for: frame(for: time, fps: fps, mode: mode), fps: fps)
    }

    static func frameAlignedDuration(
        _ duration: TimeInterval,
        fps: Double,
        mode: FrameRoundingMode = .nearest
    ) -> TimeInterval {
        time(for: frameCount(duration: duration, fps: fps, mode: mode), fps: fps)
    }

    static func frameDuration(fps: Double) -> CMTime {
        rate(for: fps).frameDuration
    }

    static func frameDurationSeconds(fps: Double) -> TimeInterval {
        time(for: 1, fps: fps)
    }

    static func framesPerSecond(
        forFrameDuration frameDuration: CMTime,
        fallback: Double = defaultFPS
    ) -> Double {
        let duration = seconds(from: frameDuration)
        guard duration > 0 else {
            return fallback > 0 ? normalizeFPS(fallback) : 0
        }
        return normalizeFPS(1 / duration)
    }

    static func unitsPerFrame(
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

    static func clockText(frame: Int, fps: Double) -> String {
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

    static func durationText(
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

    private static func roundedPositiveRational(
        numerator: Int64,
        denominator: Int64,
        mode: FrameRoundingMode
    ) -> Int {
        guard numerator > 0, denominator > 0 else { return 0 }
        let quotient = numerator / denominator
        let remainder = numerator % denominator
        let resolved: Int64
        switch mode {
        case .floor:
            resolved = quotient
        case .nearest:
            let threshold = (denominator / 2) + (denominator % 2)
            resolved = quotient + (remainder >= threshold ? 1 : 0)
        case .ceil:
            resolved = quotient + (remainder > 0 ? 1 : 0)
        }
        if resolved >= Int64(Int.max) { return Int.max }
        return max(0, Int(resolved))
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
