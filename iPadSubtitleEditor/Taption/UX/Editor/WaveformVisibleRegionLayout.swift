import Foundation

struct WaveformVisibleRegionLayout: Equatable, Sendable {
    let sampleStart: TimeInterval
    let sampleEnd: TimeInterval
    let leadingFraction: Double
    let widthFraction: Double

    static func resolve(
        visibleRange: ClosedRange<TimeInterval>,
        waveformDuration: TimeInterval
    ) -> WaveformVisibleRegionLayout? {
        let visibleStart = max(0, visibleRange.lowerBound)
        let visibleEnd = max(visibleStart, visibleRange.upperBound)
        let visibleDuration = visibleEnd - visibleStart
        guard visibleDuration > 0 else { return nil }

        let safeWaveformDuration = max(0, waveformDuration)
        let sampleStart = min(safeWaveformDuration, visibleStart)
        let sampleEnd = min(safeWaveformDuration, visibleEnd)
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
