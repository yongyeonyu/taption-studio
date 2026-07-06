import Foundation

nonisolated struct WaveformCacheDescriptor: Equatable, Sendable {
    nonisolated static let schema = "taption.waveform.low_resolution_cache.v1"

    let sourceID: String
    let duration: TimeInterval
    let fps: Double
    let sourcePeakCount: Int
    let sourcePointsPerSecond: Double
}

nonisolated struct WaveformCacheLevel: Equatable, Sendable {
    let decimation: Int
    let peaks: [Float]

    nonisolated var peakCount: Int {
        peaks.count
    }
}

nonisolated struct WaveformSpeechRange: Equatable, Codable, Sendable {
    let start: TimeInterval
    let end: TimeInterval

    nonisolated init(start: TimeInterval, end: TimeInterval) {
        self.start = min(start, end)
        self.end = max(start, end)
    }

    nonisolated func contains(_ time: TimeInterval) -> Bool {
        time >= start && time < end
    }
}

nonisolated struct WaveformCacheColumn: Equatable, Sendable {
    let peak: Float
    let height: Int
    let isSpeech: Bool
}

nonisolated struct WaveformLowResolutionCache: Equatable, Sendable {
    nonisolated static let maxLevels = 8
    nonisolated static let targetSamplesPerPixel = 2.0

    let descriptor: WaveformCacheDescriptor
    let levels: [WaveformCacheLevel]

    nonisolated static let empty = WaveformLowResolutionCache(
        descriptor: WaveformCacheDescriptor(
            sourceID: "",
            duration: 0,
            fps: 30,
            sourcePeakCount: 0,
            sourcePointsPerSecond: 0
        ),
        levels: []
    )

    nonisolated var isEmpty: Bool {
        levels.allSatisfy { $0.peaks.isEmpty }
    }

    nonisolated func updatingDescriptor(
        duration: TimeInterval? = nil,
        fps: Double? = nil,
        sourceID: String? = nil
    ) -> WaveformLowResolutionCache {
        let resolvedDuration = max(0, duration ?? descriptor.duration)
        let peakCount = descriptor.sourcePeakCount
        let updatedDescriptor = WaveformCacheDescriptor(
            sourceID: sourceID ?? descriptor.sourceID,
            duration: resolvedDuration,
            fps: fps.map(FrameClockSync.normalizeFPS) ?? descriptor.fps,
            sourcePeakCount: peakCount,
            sourcePointsPerSecond: resolvedDuration > 0 ? Double(peakCount) / resolvedDuration : 0
        )
        return WaveformLowResolutionCache(descriptor: updatedDescriptor, levels: levels)
    }

    nonisolated static func build(
        peaks: [Float],
        duration: TimeInterval,
        fps: Double,
        sourceID: String,
        maxLevels: Int = Self.maxLevels
    ) -> WaveformLowResolutionCache {
        let normalizedPeaks = WaveformPeaks.normalize(peaks.map { peak in
            guard peak.isFinite else { return 0 }
            return max(0, abs(peak))
        })
        let resolvedDuration = max(0, duration)
        let descriptor = WaveformCacheDescriptor(
            sourceID: sourceID,
            duration: resolvedDuration,
            fps: FrameClockSync.normalizeFPS(fps),
            sourcePeakCount: normalizedPeaks.count,
            sourcePointsPerSecond: resolvedDuration > 0 ? Double(normalizedPeaks.count) / resolvedDuration : 0
        )
        guard !normalizedPeaks.isEmpty, maxLevels > 0 else {
            return WaveformLowResolutionCache(descriptor: descriptor, levels: [])
        }

        var builtLevels = [
            WaveformCacheLevel(decimation: 1, peaks: normalizedPeaks)
        ]
        var currentPeaks = normalizedPeaks
        var decimation = 1
        while builtLevels.count < maxLevels, currentPeaks.count > 1 {
            decimation *= 2
            currentPeaks = maxPool(currentPeaks, groupSize: 2)
            builtLevels.append(WaveformCacheLevel(decimation: decimation, peaks: currentPeaks))
        }

        return WaveformLowResolutionCache(descriptor: descriptor, levels: builtLevels)
    }

    func level(forVisibleDuration visibleDuration: TimeInterval, pixelWidth: Int) -> WaveformCacheLevel? {
        guard !levels.isEmpty else {
            return nil
        }
        let safePixelWidth = max(1, pixelWidth)
        let duration = max(0.001, descriptor.duration)
        let visibleRatio = max(0, min(1, visibleDuration / duration))
        let sourceVisiblePoints = max(1, Int(ceil(Double(descriptor.sourcePeakCount) * visibleRatio)))
        let targetPoints = max(1, Int(ceil(Double(safePixelWidth) * Self.targetSamplesPerPixel)))
        let maximumDecimation = max(1, sourceVisiblePoints / targetPoints)

        return levels
            .filter { $0.decimation <= maximumDecimation }
            .max { $0.decimation < $1.decimation }
            ?? levels.first
    }

    func columns(
        width: Int,
        visibleStart: TimeInterval = 0,
        visibleEnd: TimeInterval? = nil,
        maxHeight: Int = 14,
        speechRanges: [WaveformSpeechRange] = [],
        // Injectable for tests: the flag is launch-frozen (slice-0a), so
        // in-process setenv can no longer steer this path.
        mode: TimelineRenderPerformanceTuning.WaveformColumnMode =
            TimelineRenderPerformanceTuning.waveformColumnMode
    ) -> [WaveformCacheColumn] {
        if mode == .baseline {
            return baselineColumns(
                width: width,
                visibleStart: visibleStart,
                visibleEnd: visibleEnd,
                maxHeight: maxHeight,
                speechRanges: speechRanges
            )
        }
        if mode == .optimizedLegacy {
            return optimizedLegacyColumns(
                width: width,
                visibleStart: visibleStart,
                visibleEnd: visibleEnd,
                maxHeight: maxHeight,
                speechRanges: speechRanges
            )
        }
        return optimizedColumns(
            width: width,
            visibleStart: visibleStart,
            visibleEnd: visibleEnd,
            maxHeight: maxHeight,
            speechRanges: speechRanges
        )
    }

    private func baselineColumns(
        width: Int,
        visibleStart: TimeInterval,
        visibleEnd: TimeInterval?,
        maxHeight: Int,
        speechRanges: [WaveformSpeechRange]
    ) -> [WaveformCacheColumn] {
        let safeWidth = max(0, width)
        guard safeWidth > 0, descriptor.duration > 0 else {
            return []
        }
        let start = max(0, min(descriptor.duration, visibleStart))
        let end = max(start, min(descriptor.duration, visibleEnd ?? descriptor.duration))
        let visibleDuration = max(0.001, end - start)
        guard let level = level(forVisibleDuration: visibleDuration, pixelWidth: safeWidth),
              !level.peaks.isEmpty else {
            return []
        }

        var columns: [WaveformCacheColumn] = []
        columns.reserveCapacity(safeWidth)
        for x in 0..<safeWidth {
            let progress = Double(x) / Double(max(1, safeWidth))
            let time = start + visibleDuration * progress
            let peakIndex = clampedPeakIndex(time: time, levelPeakCount: level.peaks.count)
            let peak = max(0, min(1, abs(level.peaks[peakIndex])))
            let isSpeech = speechRanges.contains { $0.contains(time) }
            columns.append(
                WaveformCacheColumn(
                    peak: peak,
                    height: max(1, Int(peak * Float(max(1, maxHeight)))),
                    isSpeech: isSpeech
                )
            )
        }
        return columns
    }

    private func optimizedLegacyColumns(
        width: Int,
        visibleStart: TimeInterval,
        visibleEnd: TimeInterval?,
        maxHeight: Int,
        speechRanges: [WaveformSpeechRange]
    ) -> [WaveformCacheColumn] {
        let safeWidth = max(0, width)
        let duration = descriptor.duration
        guard safeWidth > 0, duration > 0 else {
            return []
        }
        let start = max(0, min(duration, visibleStart))
        let end = max(start, min(duration, visibleEnd ?? duration))
        let visibleDuration = max(0.001, end - start)
        guard let level = level(forVisibleDuration: visibleDuration, pixelWidth: safeWidth),
              !level.peaks.isEmpty else {
            return []
        }

        let safeMaxHeight = Float(max(1, maxHeight))
        let peakCount = level.peaks.count
        let peakBase = Double(peakCount) * start / duration
        let peakStep = Double(peakCount) * visibleDuration / duration / Double(max(1, safeWidth))
        let hasSpeechRanges = !speechRanges.isEmpty
        let timeStep = visibleDuration / Double(max(1, safeWidth))

        var columns: [WaveformCacheColumn] = []
        columns.reserveCapacity(safeWidth)
        for x in 0..<safeWidth {
            let peakIndex = min(peakCount - 1, max(0, Int(peakBase + Double(x) * peakStep)))
            let peak = max(0, min(1, abs(level.peaks[peakIndex])))
            let isSpeech: Bool
            if hasSpeechRanges {
                let time = start + timeStep * Double(x)
                isSpeech = speechRanges.contains { $0.contains(time) }
            } else {
                isSpeech = false
            }
            columns.append(
                WaveformCacheColumn(
                    peak: peak,
                    height: max(1, Int(peak * safeMaxHeight)),
                    isSpeech: isSpeech
                )
            )
        }
        return columns
    }

    private func optimizedColumns(
        width: Int,
        visibleStart: TimeInterval,
        visibleEnd: TimeInterval?,
        maxHeight: Int,
        speechRanges: [WaveformSpeechRange]
    ) -> [WaveformCacheColumn] {
        let safeWidth = max(0, width)
        let duration = descriptor.duration
        guard safeWidth > 0, duration > 0 else {
            return []
        }
        let start = max(0, min(duration, visibleStart))
        let end = max(start, min(duration, visibleEnd ?? duration))
        let visibleDuration = max(0.001, end - start)
        guard let level = level(forVisibleDuration: visibleDuration, pixelWidth: safeWidth),
              !level.peaks.isEmpty else {
            return []
        }

        let peaks = level.peaks
        let peakCount = peaks.count
        let safeMaxHeight = Float(max(1, maxHeight))
        let peakBase = Double(peakCount) * start / duration
        let peakStep = Double(peakCount) * visibleDuration / duration / Double(max(1, safeWidth))

        if speechRanges.isEmpty {
            return Array(unsafeUninitializedCapacity: safeWidth) { buffer, initializedCount in
                var peakPosition = peakBase
                for columnIndex in 0..<safeWidth {
                    let peakIndex = min(peakCount - 1, max(0, Int(peakPosition)))
                    let peak = peaks[peakIndex]
                    buffer[columnIndex] = WaveformCacheColumn(
                        peak: peak,
                        height: max(1, Int(peak * safeMaxHeight)),
                        isSpeech: false
                    )
                    peakPosition += peakStep
                }
                initializedCount = safeWidth
            }
        }

        let ranges = speechRanges.sorted { lhs, rhs in
            if lhs.start == rhs.start {
                return lhs.end < rhs.end
            }
            return lhs.start < rhs.start
        }
        let timeStep = visibleDuration / Double(max(1, safeWidth))

        return Array(unsafeUninitializedCapacity: safeWidth) { buffer, initializedCount in
            var peakPosition = peakBase
            var time = start
            var speechIndex = 0

            for columnIndex in 0..<safeWidth {
                while speechIndex < ranges.count, time >= ranges[speechIndex].end {
                    speechIndex += 1
                }

                let peakIndex = min(peakCount - 1, max(0, Int(peakPosition)))
                let peak = peaks[peakIndex]
                let isSpeech = speechIndex < ranges.count && ranges[speechIndex].contains(time)
                buffer[columnIndex] = WaveformCacheColumn(
                    peak: peak,
                    height: max(1, Int(peak * safeMaxHeight)),
                    isSpeech: isSpeech
                )

                peakPosition += peakStep
                time += timeStep
            }
            initializedCount = safeWidth
        }
    }

    private func clampedPeakIndex(time: TimeInterval, levelPeakCount: Int) -> Int {
        guard levelPeakCount > 1, descriptor.duration > 0 else {
            return 0
        }
        let progress = max(0, min(1, time / descriptor.duration))
        return min(levelPeakCount - 1, Int(progress * Double(levelPeakCount)))
    }

    private nonisolated static func maxPool(_ peaks: [Float], groupSize: Int) -> [Float] {
        guard groupSize > 1, !peaks.isEmpty else {
            return peaks
        }

        var pooled: [Float] = []
        pooled.reserveCapacity(Int(ceil(Double(peaks.count) / Double(groupSize))))
        var cursor = 0
        while cursor < peaks.count {
            let end = min(cursor + groupSize, peaks.count)
            pooled.append(peaks[cursor..<end].max() ?? 0)
            cursor = end
        }
        return pooled
    }
}
