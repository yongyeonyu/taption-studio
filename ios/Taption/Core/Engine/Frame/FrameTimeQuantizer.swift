import AVFoundation
import Foundation
import TaptionCoreEngine

nonisolated enum FrameRoundingMode: Sendable {
    case floor
    case nearest
    case ceil

    fileprivate var packageValue: TaptionCoreEngine.FrameRoundingMode {
        switch self {
        case .floor: .floor
        case .nearest: .nearest
        case .ceil: .ceil
        }
    }
}

/// App-facing frame-rate value. CoreMedia conversion stays in this adapter;
/// exact rational math is owned by `TaptionCoreEngine`.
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

    fileprivate init(_ packageValue: TaptionCoreEngine.FrameTimeRate) {
        numerator = packageValue.numerator
        denominator = packageValue.denominator
    }

    fileprivate var packageValue: TaptionCoreEngine.FrameTimeRate {
        TaptionCoreEngine.FrameTimeRate(
            numerator: numerator,
            denominator: denominator
        )
    }
}

/// Canonical app seam for media-framework time values.
///
/// Every Foundation-only calculation delegates to `TaptionCoreEngine`; only
/// `CMTime` construction and extraction remain here.
nonisolated enum FrameTimeQuantizer {
    static let defaultFPS = TaptionCoreEngine.FrameTimeQuantizer.defaultFPS

    static func rate(for fps: Double) -> FrameTimeRate {
        FrameTimeRate(TaptionCoreEngine.FrameTimeQuantizer.rate(for: fps))
    }

    static func normalizeFPS(_ fps: Double) -> Double {
        TaptionCoreEngine.FrameTimeQuantizer.normalizeFPS(fps)
    }

    static func rateSignature(fps: Double) -> String {
        TaptionCoreEngine.FrameTimeQuantizer.rateSignature(fps: fps)
    }

    static func rateCacheKey(fps: Double) -> Int {
        TaptionCoreEngine.FrameTimeQuantizer.rateCacheKey(fps: fps)
    }

    static func frame(
        for time: TimeInterval,
        fps: Double,
        mode: FrameRoundingMode = .nearest
    ) -> Int {
        TaptionCoreEngine.FrameTimeQuantizer.frame(
            for: time,
            fps: fps,
            mode: mode.packageValue
        )
    }

    static func frame(
        for time: TimeInterval,
        rate: FrameTimeRate,
        mode: FrameRoundingMode = .nearest
    ) -> Int {
        TaptionCoreEngine.FrameTimeQuantizer.frame(
            for: time,
            rate: rate.packageValue,
            mode: mode.packageValue
        )
    }

    /// Converts a rational `CMTime` without first reducing it to floating-point
    /// seconds. This media-framework adapter preserves the package arithmetic.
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

    static func quantizedFrameValue(
        _ frameValue: Double,
        mode: FrameRoundingMode = .nearest
    ) -> Double {
        TaptionCoreEngine.FrameTimeQuantizer.quantizedFrameValue(
            frameValue,
            mode: mode.packageValue
        )
    }

    static func continuousFrameValue(
        for time: TimeInterval,
        fps: Double
    ) -> Double {
        TaptionCoreEngine.FrameTimeQuantizer.continuousFrameValue(for: time, fps: fps)
    }

    static func time(for frame: Int, fps: Double) -> TimeInterval {
        TaptionCoreEngine.FrameTimeQuantizer.time(for: frame, fps: fps)
    }

    static func time(for frame: Int, rate: FrameTimeRate) -> TimeInterval {
        TaptionCoreEngine.FrameTimeQuantizer.time(for: frame, rate: rate.packageValue)
    }

    static func time(forFrameCount frameCount: Double, fps: Double) -> TimeInterval {
        TaptionCoreEngine.FrameTimeQuantizer.time(forFrameCount: frameCount, fps: fps)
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
        TaptionCoreEngine.FrameTimeQuantizer.frameCount(
            duration: duration,
            fps: fps,
            mode: mode.packageValue
        )
    }

    static func frameCount(
        duration: CMTime,
        fps: Double,
        mode: FrameRoundingMode = .nearest
    ) -> Int {
        frame(for: duration, fps: fps, mode: mode)
    }

    static func clampedFrame(_ frame: Int, totalFrames: Int) -> Int {
        TaptionCoreEngine.FrameTimeQuantizer.clampedFrame(frame, totalFrames: totalFrames)
    }

    static func frame(
        forNormalizedPosition position: Double,
        totalFrames: Int,
        mode: FrameRoundingMode = .nearest
    ) -> Int {
        TaptionCoreEngine.FrameTimeQuantizer.frame(
            forNormalizedPosition: position,
            totalFrames: totalFrames,
            mode: mode.packageValue
        )
    }

    static func snappedTime(
        _ time: TimeInterval,
        fps: Double,
        mode: FrameRoundingMode = .nearest
    ) -> TimeInterval {
        TaptionCoreEngine.FrameTimeQuantizer.snappedTime(
            time,
            fps: fps,
            mode: mode.packageValue
        )
    }

    static func frameAlignedDuration(
        _ duration: TimeInterval,
        fps: Double,
        mode: FrameRoundingMode = .nearest
    ) -> TimeInterval {
        TaptionCoreEngine.FrameTimeQuantizer.frameAlignedDuration(
            duration,
            fps: fps,
            mode: mode.packageValue
        )
    }

    static func frameDuration(fps: Double) -> CMTime {
        rate(for: fps).frameDuration
    }

    static func frameDurationSeconds(fps: Double) -> TimeInterval {
        TaptionCoreEngine.FrameTimeQuantizer.frameDurationSeconds(fps: fps)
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
        TaptionCoreEngine.FrameTimeQuantizer.unitsPerFrame(
            timescale: timescale,
            fps: fps,
            mode: mode.packageValue
        )
    }

    static func clockText(frame: Int, fps: Double) -> String {
        TaptionCoreEngine.FrameTimeQuantizer.clockText(frame: frame, fps: fps)
    }

    static func durationText(
        frameCount: Int,
        fps: Double,
        decimalPlaces: Int
    ) -> String {
        TaptionCoreEngine.FrameTimeQuantizer.durationText(
            frameCount: frameCount,
            fps: fps,
            decimalPlaces: decimalPlaces
        )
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
}
