import Combine
import Foundation

nonisolated struct WaveformColumnRenderSignature: Equatable, Sendable {
    let sourceID: String
    let durationMicros: Int64
    let fpsMilliframe: Int64
    let sourcePeakCount: Int
    let sourcePointsPerSecondMilli: Int64
    let levelSignature: [LevelSignature]
    let width: Int
    let visibleStartMicros: Int64
    let visibleEndMicros: Int64
    let maxHeight: Int
    let columnMode: String

    nonisolated struct LevelSignature: Equatable, Sendable {
        let decimation: Int
        let peakCount: Int
    }

    init(
        cache: WaveformLowResolutionCache,
        width: Int,
        visibleStart: TimeInterval,
        visibleEnd: TimeInterval,
        maxHeight: Int
    ) {
        sourceID = cache.descriptor.sourceID
        durationMicros = Int64((cache.descriptor.duration * 1_000_000).rounded())
        fpsMilliframe = Int64((cache.descriptor.fps * 1_000).rounded())
        sourcePeakCount = cache.descriptor.sourcePeakCount
        sourcePointsPerSecondMilli = Int64((cache.descriptor.sourcePointsPerSecond * 1_000).rounded())
        levelSignature = cache.levels.map {
            LevelSignature(decimation: $0.decimation, peakCount: $0.peakCount)
        }
        self.width = max(0, width)
        visibleStartMicros = Int64((visibleStart * 1_000_000).rounded())
        visibleEndMicros = Int64((visibleEnd * 1_000_000).rounded())
        self.maxHeight = max(1, maxHeight)
        columnMode = TimelineRenderPerformanceTuning.waveformColumnMode.rawValue
    }
}

@MainActor
final class WaveformColumnRenderCache: ObservableObject {
    private var lastSignature: WaveformColumnRenderSignature?
    private var lastColumns: [WaveformCacheColumn] = []
    private(set) var rebuildCount = 0

    func columns(
        cache: WaveformLowResolutionCache,
        width: Int,
        visibleStart: TimeInterval,
        visibleEnd: TimeInterval,
        maxHeight: Int
    ) -> [WaveformCacheColumn] {
        let signature = WaveformColumnRenderSignature(
            cache: cache,
            width: width,
            visibleStart: visibleStart,
            visibleEnd: visibleEnd,
            maxHeight: maxHeight
        )
        if signature == lastSignature {
            return lastColumns
        }

        let columns = cache.columns(
            width: width,
            visibleStart: visibleStart,
            visibleEnd: visibleEnd,
            maxHeight: maxHeight
        )
        lastSignature = signature
        lastColumns = columns
        rebuildCount += 1
        return columns
    }
}
