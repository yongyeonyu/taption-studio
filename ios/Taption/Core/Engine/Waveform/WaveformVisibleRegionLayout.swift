import Foundation

nonisolated enum WaveformVideoDurationContract {
    static func authoritativeDuration(
        totalFrames: Int,
        fps: Double,
        fallback: TimeInterval
    ) -> TimeInterval {
        guard totalFrames > 0, fps.isFinite, fps > 0 else {
            return fallback.isFinite ? max(fallback, 0) : 0
        }
        return FrameTimeQuantizer.time(for: totalFrames, fps: fps)
    }
}

nonisolated struct WaveformAbsoluteFrameCoverage: Equatable, Sendable {
    let totalFrames: Int
    let fps: Double
    let duration: TimeInterval

    init(waveformDuration: TimeInterval, fps: Double) {
        let resolvedFPS = FrameTimeQuantizer.normalizeFPS(fps)
        let resolvedTotalFrames = FrameTimeQuantizer.frameCount(
            duration: waveformDuration,
            fps: resolvedFPS
        )
        self.totalFrames = resolvedTotalFrames
        self.fps = resolvedFPS
        self.duration = FrameTimeQuantizer.time(
            for: resolvedTotalFrames,
            fps: resolvedFPS
        )
    }

    func visibleLayout(
        for visibleRange: ClosedRange<TimeInterval>
    ) -> WaveformVisibleRegionLayout? {
        WaveformVisibleRegionLayout.resolve(
            visibleRange: visibleRange,
            waveformDuration: duration
        )
    }
}

struct WaveformVisibleRegionLayout: Equatable, Sendable {
    let sampleStart: TimeInterval
    let sampleEnd: TimeInterval
    let leadingFraction: Double
    let widthFraction: Double

    static func resolve(
        visibleRange: ClosedRange<TimeInterval>,
        waveformDuration: TimeInterval
    ) -> WaveformVisibleRegionLayout? {
        let visibleStart = visibleRange.lowerBound
        let visibleEnd = visibleRange.upperBound
        let visibleDuration = visibleEnd - visibleStart
        guard visibleDuration > 0 else { return nil }

        let safeWaveformDuration = max(0, waveformDuration)
        let sampleStart = max(0, min(safeWaveformDuration, visibleStart))
        let sampleEnd = max(0, min(safeWaveformDuration, visibleEnd))
        let overlapDuration = sampleEnd - sampleStart
        guard overlapDuration > 0 else { return nil }

        let leadingFraction = max(0, min(1, (sampleStart - visibleStart) / visibleDuration))
        let widthFraction = max(0, min(1 - leadingFraction, overlapDuration / visibleDuration))
        guard widthFraction > 0 else { return nil }

        return WaveformVisibleRegionLayout(
            sampleStart: sampleStart,
            sampleEnd: sampleEnd,
            leadingFraction: leadingFraction,
            widthFraction: widthFraction
        )
    }
}
