import Foundation
import OSLog

nonisolated struct WaveformCacheDescriptor: Equatable, Sendable {
    nonisolated static let schema = "taption.waveform.low_resolution_cache.v1"

    let sourceID: String
    let duration: TimeInterval
    let fps: Double
    let sourcePeakCount: Int
    let sourcePointsPerSecond: Double
}

nonisolated struct WaveformTimelineCoverageDiagnostics: Equatable, Sendable {
    private static let logger = Logger(
        subsystem: "com.taption.studio",
        category: "WaveformCoverage"
    )

    let totalFrames: Int
    let canonicalDuration: TimeInterval
    let descriptorDuration: TimeInterval
    let descriptorEndFrame: Int
    let peakCoverageEndFrame: Int
    let endpointDeltaFrames: Int
    /// Contract 13 acceptance metric: the presented waveform length in frames
    /// minus the timeline length in frames. Must be 0. `endpointDeltaFrames`
    /// measures the decoded peak grid against the timeline; this measures the
    /// descriptor the renderer actually ratio-maps against.
    let waveformLengthDeltaFrames: Int
    let peakCount: Int
    let sourcePointsPerSecond: Double
    let lastNonzeroPeakIndex: Int?
    let lastNonzeroFrame: Int
    let lastAudiblePeakIndex: Int?
    let lastAudibleFrame: Int
    let trailingSilentFrames: Int
    let trailingSilentSeconds: TimeInterval
    let tailMaximumPeak: Float
    let speechRangeCount: Int
    let lastSpeechEndFrame: Int
    let vadRangeOutsideTimelineCount: Int
    let isWaveformCoverageExact: Bool
    let isVADWithinTimeline: Bool
    let fpsSignature: String

    static func evaluate(
        peaks: [Float],
        descriptorDuration: TimeInterval,
        sourcePointsPerSecond: Double,
        totalFrames: Int,
        fps: Double,
        speechRanges: [WaveformSpeechRange],
        audibleThreshold: Float = 0.002
    ) -> WaveformTimelineCoverageDiagnostics {
        let resolvedFPS = FrameTimeQuantizer.normalizeFPS(fps)
        let resolvedTotalFrames = max(0, totalFrames)
        let canonicalDuration = FrameTimeQuantizer.time(
            for: resolvedTotalFrames,
            fps: resolvedFPS
        )
        let resolvedDescriptorDuration = descriptorDuration.isFinite
            && descriptorDuration > 0
            ? descriptorDuration
            : canonicalDuration
        let resolvedPointsPerSecond = sourcePointsPerSecond.isFinite
            && sourcePointsPerSecond > 0
            ? sourcePointsPerSecond
            : (
                resolvedDescriptorDuration > 0
                    ? Double(peaks.count) / resolvedDescriptorDuration
                    : 0
            )
        let descriptorEndFrame = FrameTimeQuantizer.frameCount(
            duration: resolvedDescriptorDuration,
            fps: resolvedFPS,
            mode: .nearest
        )
        let peakCoverageDuration = resolvedPointsPerSecond > 0
            ? Double(peaks.count) / resolvedPointsPerSecond
            : resolvedDescriptorDuration
        let peakCoverageEndFrame = FrameTimeQuantizer.frameCount(
            duration: peakCoverageDuration,
            fps: resolvedFPS,
            mode: .nearest
        )
        let endpointDeltaFrames = peakCoverageEndFrame - resolvedTotalFrames
        let waveformLengthDeltaFrames = descriptorEndFrame - resolvedTotalFrames

        var lastNonzeroPeakIndex: Int?
        var lastAudiblePeakIndex: Int?
        for index in peaks.indices.reversed() {
            let peak = peaks[index]
            guard peak.isFinite else { continue }
            let magnitude = abs(peak)
            if lastNonzeroPeakIndex == nil, magnitude > 0 {
                lastNonzeroPeakIndex = index
            }
            if magnitude >= audibleThreshold {
                lastAudiblePeakIndex = index
                break
            }
        }

        func endFrame(forPeakAt index: Int?) -> Int {
            guard let index, !peaks.isEmpty else { return 0 }
            let endPosition = Double(index + 1) / Double(peaks.count)
            let endTime = resolvedDescriptorDuration * endPosition
            return FrameTimeQuantizer.clampedFrame(
                FrameTimeQuantizer.frame(
                    for: endTime,
                    fps: resolvedFPS,
                    mode: .ceil
                ),
                totalFrames: resolvedTotalFrames
            )
        }

        let lastNonzeroFrame = endFrame(forPeakAt: lastNonzeroPeakIndex)
        let lastAudibleFrame = endFrame(forPeakAt: lastAudiblePeakIndex)
        let trailingSilentFrames = max(0, resolvedTotalFrames - lastAudibleFrame)
        let trailingSilentSeconds = FrameTimeQuantizer.time(
            for: trailingSilentFrames,
            fps: resolvedFPS
        )
        let tailPeakCount = min(
            peaks.count,
            max(1, Int(ceil(resolvedPointsPerSecond * 5)))
        )
        let tailMaximumPeak = peaks.suffix(tailPeakCount).reduce(Float.zero) { current, peak in
            guard peak.isFinite else { return current }
            return max(current, abs(peak))
        }

        let lastSpeechEndFrame = speechRanges.reduce(0) { current, range in
            max(
                current,
                FrameTimeQuantizer.frame(
                    for: range.end,
                    fps: resolvedFPS,
                    mode: .ceil
                )
            )
        }
        let oneFrameDuration = FrameTimeQuantizer.frameDurationSeconds(fps: resolvedFPS)
        let vadRangeOutsideTimelineCount = speechRanges.reduce(0) { count, range in
            let isOutside = !range.start.isFinite
                || !range.end.isFinite
                || range.start < -oneFrameDuration
                || range.end > canonicalDuration + oneFrameDuration
            return count + (isOutside ? 1 : 0)
        }
        let isWaveformCoverageExact = abs(descriptorEndFrame - resolvedTotalFrames) <= 1
            && abs(endpointDeltaFrames) <= 1
        let isVADWithinTimeline = vadRangeOutsideTimelineCount == 0

        return WaveformTimelineCoverageDiagnostics(
            totalFrames: resolvedTotalFrames,
            canonicalDuration: canonicalDuration,
            descriptorDuration: resolvedDescriptorDuration,
            descriptorEndFrame: descriptorEndFrame,
            peakCoverageEndFrame: peakCoverageEndFrame,
            endpointDeltaFrames: endpointDeltaFrames,
            waveformLengthDeltaFrames: waveformLengthDeltaFrames,
            peakCount: peaks.count,
            sourcePointsPerSecond: resolvedPointsPerSecond,
            lastNonzeroPeakIndex: lastNonzeroPeakIndex,
            lastNonzeroFrame: lastNonzeroFrame,
            lastAudiblePeakIndex: lastAudiblePeakIndex,
            lastAudibleFrame: lastAudibleFrame,
            trailingSilentFrames: trailingSilentFrames,
            trailingSilentSeconds: trailingSilentSeconds,
            tailMaximumPeak: tailMaximumPeak,
            speechRangeCount: speechRanges.count,
            lastSpeechEndFrame: min(lastSpeechEndFrame, resolvedTotalFrames),
            vadRangeOutsideTimelineCount: vadRangeOutsideTimelineCount,
            isWaveformCoverageExact: isWaveformCoverageExact,
            isVADWithinTimeline: isVADWithinTimeline,
            fpsSignature: FrameTimeQuantizer.rateSignature(fps: resolvedFPS)
        )
    }

    static func record(
        reason: String,
        peaks: [Float],
        cache: WaveformLowResolutionCache,
        totalFrames: Int,
        fps: Double,
        speechRanges: [WaveformSpeechRange]
    ) {
        let result = evaluate(
            peaks: peaks,
            descriptorDuration: cache.descriptor.duration,
            sourcePointsPerSecond: cache.descriptor.sourcePointsPerSecond,
            totalFrames: totalFrames,
            fps: fps,
            speechRanges: speechRanges
        )
        let status = result.isWaveformCoverageExact && result.isVADWithinTimeline
            ? "ok"
            : "mismatch"
        AutomationLogger.shared.log(
            "waveform_timeline_coverage",
            fields: [
                "reason": .string(reason),
                "source_id": .string(cache.descriptor.sourceID),
                "fps": .double(FrameTimeQuantizer.normalizeFPS(fps)),
                "fps_signature": .string(result.fpsSignature),
                "total_frames": .int(result.totalFrames),
                "canonical_duration": .double(result.canonicalDuration),
                "descriptor_duration": .double(result.descriptorDuration),
                "descriptor_end_frame": .int(result.descriptorEndFrame),
                "peak_coverage_end_frame": .int(result.peakCoverageEndFrame),
                "endpoint_delta_frames": .int(result.endpointDeltaFrames),
                "waveform_length_delta_frames": .int(
                    result.waveformLengthDeltaFrames
                ),
                "peak_count": .int(result.peakCount),
                "source_points_per_second": .double(result.sourcePointsPerSecond),
                "last_nonzero_peak_index": .int(result.lastNonzeroPeakIndex ?? -1),
                "last_nonzero_frame": .int(result.lastNonzeroFrame),
                "last_audible_peak_index": .int(result.lastAudiblePeakIndex ?? -1),
                "last_audible_frame": .int(result.lastAudibleFrame),
                "trailing_silent_frames": .int(result.trailingSilentFrames),
                "trailing_silent_seconds": .double(result.trailingSilentSeconds),
                "tail_maximum_peak": .double(Double(result.tailMaximumPeak)),
                "speech_range_count": .int(result.speechRangeCount),
                "last_speech_end_frame": .int(result.lastSpeechEndFrame),
                "vad_range_outside_timeline_count": .int(
                    result.vadRangeOutsideTimelineCount
                ),
                "waveform_coverage_exact": .bool(result.isWaveformCoverageExact),
                "vad_within_timeline": .bool(result.isVADWithinTimeline),
                "status": .string(status)
            ]
        )
        logger.info(
            "reason=\(reason, privacy: .public) total_frames=\(result.totalFrames) descriptor_end_frame=\(result.descriptorEndFrame) peak_end_frame=\(result.peakCoverageEndFrame) delta_frames=\(result.endpointDeltaFrames) length_delta_frames=\(result.waveformLengthDeltaFrames) last_audible_frame=\(result.lastAudibleFrame) trailing_silent_frames=\(result.trailingSilentFrames) last_vad_frame=\(result.lastSpeechEndFrame) status=\(status, privacy: .public)"
        )
    }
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

    /// Extends timeline-owned presentation with explicit zero-amplitude samples
    /// while preserving the decoded source sample spacing. This prevents a
    /// generated black/silent tail from stretching the final source peaks.
    nonisolated func extendingWithSilence(toDuration duration: TimeInterval) -> WaveformLowResolutionCache {
        let resolvedDuration = max(0, duration)
        guard resolvedDuration > descriptor.duration,
              descriptor.sourcePointsPerSecond.isFinite,
              descriptor.sourcePointsPerSecond > 0,
              descriptor.sourcePeakCount > 0 else {
            return updatingDescriptor(duration: resolvedDuration)
        }
        let targetPeakCount = max(
            descriptor.sourcePeakCount,
            Int(ceil(resolvedDuration * descriptor.sourcePointsPerSecond))
        )
        let extendedLevels = levels.map { level in
            let targetLevelCount = max(
                level.peaks.count,
                Int(ceil(Double(targetPeakCount) / Double(max(1, level.decimation))))
            )
            return WaveformCacheLevel(
                decimation: level.decimation,
                peaks: level.peaks + Array(
                    repeating: Float.zero,
                    count: targetLevelCount - level.peaks.count
                )
            )
        }
        let extendedDescriptor = WaveformCacheDescriptor(
            sourceID: descriptor.sourceID,
            duration: resolvedDuration,
            fps: descriptor.fps,
            sourcePeakCount: targetPeakCount,
            sourcePointsPerSecond: descriptor.sourcePointsPerSecond
        )
        return WaveformLowResolutionCache(
            descriptor: extendedDescriptor,
            levels: extendedLevels
        )
    }

    /// Adds preview-only leading and trailing silence without stretching the
    /// decoded source peaks. The source sample cadence stays unchanged so a
    /// translated speech range and its waveform remain on the same frame.
    nonisolated func paddingWithSilence(
        leadingDuration: TimeInterval,
        toDuration duration: TimeInterval
    ) -> WaveformLowResolutionCache {
        let resolvedLeadingDuration = max(0, leadingDuration)
        let resolvedDuration = max(
            descriptor.duration + resolvedLeadingDuration,
            duration
        )
        guard resolvedLeadingDuration > 0,
              descriptor.sourcePointsPerSecond.isFinite,
              descriptor.sourcePointsPerSecond > 0,
              descriptor.sourcePeakCount > 0 else {
            return extendingWithSilence(toDuration: resolvedDuration)
        }
        let leadingPeakCount = Int(ceil(
            resolvedLeadingDuration * descriptor.sourcePointsPerSecond
        ))
        let targetPeakCount = max(
            leadingPeakCount + descriptor.sourcePeakCount,
            Int(ceil(resolvedDuration * descriptor.sourcePointsPerSecond))
        )
        let paddedLevels = levels.map { level in
            let decimation = max(1, level.decimation)
            let leadingLevelCount = Int(ceil(
                Double(leadingPeakCount) / Double(decimation)
            ))
            let targetLevelCount = max(
                leadingLevelCount + level.peaks.count,
                Int(ceil(Double(targetPeakCount) / Double(decimation)))
            )
            let trailingLevelCount = max(
                0,
                targetLevelCount - leadingLevelCount - level.peaks.count
            )
            return WaveformCacheLevel(
                decimation: level.decimation,
                peaks: Array(repeating: .zero, count: leadingLevelCount)
                    + level.peaks
                    + Array(repeating: .zero, count: trailingLevelCount)
            )
        }
        return WaveformLowResolutionCache(
            descriptor: WaveformCacheDescriptor(
                sourceID: descriptor.sourceID,
                duration: resolvedDuration,
                fps: descriptor.fps,
                sourcePeakCount: targetPeakCount,
                sourcePointsPerSecond: descriptor.sourcePointsPerSecond
            ),
            levels: paddedLevels
        )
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
        let peakCount = level.peaks.count
        let peakBase = Double(peakCount) * start / descriptor.duration
        let peakStep = Double(peakCount) * visibleDuration
            / descriptor.duration
            / Double(max(1, safeWidth))
        for x in 0..<safeWidth {
            let progress = Double(x) / Double(max(1, safeWidth))
            let time = start + visibleDuration * progress
            let peakIndex = resolvedPeakIndex(
                columnIndex: x,
                peakBase: peakBase,
                peakStep: peakStep,
                peakCount: peakCount
            )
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
            let peakIndex = resolvedPeakIndex(
                columnIndex: x,
                peakBase: peakBase,
                peakStep: peakStep,
                peakCount: peakCount
            )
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
                for columnIndex in 0..<safeWidth {
                    let peakIndex = resolvedPeakIndex(
                        columnIndex: columnIndex,
                        peakBase: peakBase,
                        peakStep: peakStep,
                        peakCount: peakCount
                    )
                    let peak = peaks[peakIndex]
                    buffer[columnIndex] = WaveformCacheColumn(
                        peak: peak,
                        height: max(1, Int(peak * safeMaxHeight)),
                        isSpeech: false
                    )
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
            var speechIndex = 0

            for columnIndex in 0..<safeWidth {
                let time = start + Double(columnIndex) * timeStep
                while speechIndex < ranges.count, time >= ranges[speechIndex].end {
                    speechIndex += 1
                }

                let peakIndex = resolvedPeakIndex(
                    columnIndex: columnIndex,
                    peakBase: peakBase,
                    peakStep: peakStep,
                    peakCount: peakCount
                )
                let peak = peaks[peakIndex]
                let isSpeech = speechIndex < ranges.count && ranges[speechIndex].contains(time)
                buffer[columnIndex] = WaveformCacheColumn(
                    peak: peak,
                    height: max(1, Int(peak * safeMaxHeight)),
                    isSpeech: isSpeech
                )
            }
            initializedCount = safeWidth
        }
    }

    private func resolvedPeakIndex(
        columnIndex: Int,
        peakBase: Double,
        peakStep: Double,
        peakCount: Int
    ) -> Int {
        guard peakCount > 1 else { return 0 }
        let position = peakBase + Double(columnIndex) * peakStep
        let epsilon = max(0.000_000_001, abs(position) * 0.000_000_000_001)
        return min(
            peakCount - 1,
            max(0, Int((position + epsilon).rounded(.down)))
        )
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
