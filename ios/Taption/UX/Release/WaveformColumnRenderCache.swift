import Combine
import Foundation
import os

nonisolated struct WaveformColumnRenderSignature: Equatable, Hashable, Sendable {
    let sourceID: String
    let durationMicros: Int64
    let fpsMilliframe: Int64
    let sourcePeakCount: Int
    let sourcePointsPerSecondMilli: Int64
    let levelSignature: [LevelSignature]
    let selectedLevelContentFingerprint: UInt64
    let width: Int
    let visibleStartMicros: Int64
    let visibleEndMicros: Int64
    let maxHeight: Int
    let columnMode: String

    nonisolated struct LevelSignature: Equatable, Hashable, Sendable {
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
        fpsMilliframe = Int64(
            FrameTimeQuantizer.rateCacheKey(fps: cache.descriptor.fps)
        )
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
        let visibleDuration = max(0.001, visibleEnd - visibleStart)
        let selectedLevel = cache.level(forVisibleDuration: visibleDuration, pixelWidth: width)
        selectedLevelContentFingerprint = Self.contentFingerprint(for: selectedLevel)
    }

    private nonisolated static func contentFingerprint(for level: WaveformCacheLevel?) -> UInt64 {
        guard let peaks = level?.peaks, !peaks.isEmpty else {
            return 0
        }

        var hash: UInt64 = 0xcbf29ce484222325
        func mix(_ value: UInt64) {
            hash ^= value
            hash &*= 0x100000001b3
        }

        mix(UInt64(peaks.count))
        let sampleCount = min(128, peaks.count)
        if sampleCount == 1 {
            mix(UInt64(peaks[0].bitPattern))
            return hash
        }

        let denominator = max(1, sampleCount - 1)
        let lastIndex = peaks.count - 1
        for sampleIndex in 0..<sampleCount {
            let peakIndex = (sampleIndex * lastIndex) / denominator
            let peak = peaks[peakIndex]
            let bitPattern = peak.isFinite ? peak.bitPattern : Float(0).bitPattern
            mix(UInt64(peakIndex))
            mix(UInt64(bitPattern))
        }
        return hash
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
        return columns(
            cache: cache,
            width: width,
            visibleStart: visibleStart,
            visibleEnd: visibleEnd,
            maxHeight: maxHeight,
            signature: signature
        )
    }

    func columns(
        cache: WaveformLowResolutionCache,
        width: Int,
        visibleStart: TimeInterval,
        visibleEnd: TimeInterval,
        maxHeight: Int,
        signature: WaveformColumnRenderSignature
    ) -> [WaveformCacheColumn] {
        if signature == lastSignature {
            return lastColumns
        }

        let signpost = PerfSignpost.waveformSignposter.beginAnimationInterval(
            PerfSignpost.WaveformPhase.columnPreparation.signpostName
        )
        let columns = cache.columns(
            width: width,
            visibleStart: visibleStart,
            visibleEnd: visibleEnd,
            maxHeight: maxHeight
        )
        PerfSignpost.waveformSignposter.endInterval(
            PerfSignpost.WaveformPhase.columnPreparation.signpostName,
            signpost
        )
        lastSignature = signature
        lastColumns = columns
        rebuildCount += 1
        return columns
    }
}
