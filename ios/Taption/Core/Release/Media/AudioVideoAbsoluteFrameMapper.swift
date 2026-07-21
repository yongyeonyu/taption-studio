@preconcurrency import AVFoundation
import CoreMedia
import Foundation

/// Maps the actual decoded audio presentation range onto the video's absolute
/// frame domain. Waveform peaks and VAD ranges must use this same transform so
/// they cannot drift apart or finish before the final video frame.
nonisolated struct AudioVideoAbsoluteFrameMapper: Equatable, Sendable {
    static let cacheSchemaComponent = "absolute_video_frame_v2"

    let sourceStart: TimeInterval
    let sourceEnd: TimeInterval
    let totalVideoFrames: Int64
    let framesPerSecond: Double

    init(
        sourceStart: TimeInterval,
        sourceEnd: TimeInterval,
        totalVideoFrames: Int64,
        framesPerSecond: Double
    ) {
        let resolvedFPS = framesPerSecond.isFinite && framesPerSecond > 0
            ? framesPerSecond
            : 30
        let resolvedFrameCount = max(0, totalVideoFrames)
        let fallbackSourceEnd = FrameTimeQuantizer.time(
            for: Int(clamping: resolvedFrameCount),
            fps: resolvedFPS
        )
        let resolvedSourceStart = sourceStart.isFinite ? sourceStart : 0
        let candidateSourceEnd = sourceEnd.isFinite ? sourceEnd : fallbackSourceEnd

        self.sourceStart = resolvedSourceStart
        self.sourceEnd = candidateSourceEnd > resolvedSourceStart
            ? candidateSourceEnd
            : resolvedSourceStart + max(fallbackSourceEnd, 1 / resolvedFPS)
        self.totalVideoFrames = resolvedFrameCount
        self.framesPerSecond = resolvedFPS
    }

    var sourceDuration: TimeInterval {
        max(0, sourceEnd - sourceStart)
    }

    var videoDuration: TimeInterval {
        FrameTimeQuantizer.time(
            for: Int(clamping: totalVideoFrames),
            fps: framesPerSecond
        )
    }

    func targetFrame(
        forSourceTime sourceTime: TimeInterval,
        rounding: FrameRoundingMode = .nearest
    ) -> Int64 {
        guard totalVideoFrames > 0 else { return 0 }
        let finiteSourceTime = sourceTime.isFinite ? sourceTime : sourceStart
        return Int64(
            FrameTimeQuantizer.clampedFrame(
                FrameTimeQuantizer.frame(
                    for: max(0, finiteSourceTime),
                    fps: framesPerSecond,
                    mode: rounding
                ),
                totalFrames: Int(clamping: totalVideoFrames)
            )
        )
    }

    func targetTime(
        forSourceTime sourceTime: TimeInterval,
        rounding: FrameRoundingMode = .nearest
    ) -> TimeInterval {
        FrameTimeQuantizer.time(
            for: Int(
                targetFrame(
                    forSourceTime: sourceTime,
                    rounding: rounding
                )
            ),
            fps: framesPerSecond
        )
    }

    func normalizing(
        _ result: WaveformPeakResult,
        pointsPerSecond: Int? = nil
    ) -> WaveformPeakResult {
        let targetDuration = videoDuration
        // Preserve the extractor-selected output density through every branch so
        // the source peaks carry an explicit `pointsPerSecond` instead of forcing
        // a downstream `round(peakCount / duration)` inference (which is wrong for
        // short / ceil-rounded media). When the caller did not pass a density we
        // fall through to the result's own carried value.
        let stampedPointsPerSecond = pointsPerSecond ?? result.pointsPerSecond
        guard targetDuration > 0 else {
            return WaveformPeakResult(
                waveform: result.waveform,
                duration: result.duration,
                pointsPerSecond: stampedPointsPerSecond
            )
        }
        guard !result.waveform.isEmpty, result.duration.isFinite, result.duration > 0 else {
            return WaveformPeakResult(
                waveform: result.waveform,
                duration: targetDuration,
                pointsPerSecond: stampedPointsPerSecond
            )
        }

        let input = result.waveform
        let inputDuration = result.duration
        let resolvedPointsPerSecond = pointsPerSecond.map {
            Double(max(1, $0))
        } ?? (Double(input.count) / inputDuration)
        let rawTargetCount = targetDuration * resolvedPointsPerSecond
        let targetCountEpsilon = max(
            0.000_000_001,
            abs(rawTargetCount) * 0.000_000_000_001
        )
        let targetCount = max(
            1,
            Int((rawTargetCount - targetCountEpsilon).rounded(.up))
        )
        let durationTolerance = FrameTimeQuantizer.time(
            for: 1,
            fps: framesPerSecond
        ) / 1_000
        if targetCount == input.count,
           abs(targetDuration - inputDuration) <= durationTolerance {
            return WaveformPeakResult(
                waveform: input,
                duration: targetDuration,
                pointsPerSecond: stampedPointsPerSecond
            )
        }

        var output = Array(repeating: Float(0), count: targetCount)
        let copyCount = min(input.count, output.count)
        if copyCount > 0 {
            output.replaceSubrange(0..<copyCount, with: input.prefix(copyCount))
        }

        return WaveformPeakResult(
            waveform: output,
            duration: targetDuration,
            pointsPerSecond: stampedPointsPerSecond
        )
    }

    func normalizing(
        _ result: AudioSpeechRegionExtractionResult
    ) -> AudioSpeechRegionExtractionResult {
        let mappedRanges = result.speechRanges.compactMap { range -> WaveformSpeechRange? in
            let start = targetTime(forSourceTime: range.start, rounding: .floor)
            let end = targetTime(forSourceTime: range.end, rounding: .ceil)
            guard end > start else { return nil }
            return WaveformSpeechRange(
                start: max(0, min(videoDuration, start)),
                end: max(0, min(videoDuration, end))
            )
        }

        return AudioSpeechRegionExtractionResult(
            speechRanges: merge(mappedRanges),
            duration: videoDuration,
            detectorLabel: result.detectorLabel,
            detectorSource: result.detectorSource,
            failureDescription: result.failureDescription
        )
    }

    func normalizing(
        _ result: AudioWaveformSpeechExtractionResult,
        waveformPointsPerSecond: Int? = nil
    ) -> AudioWaveformSpeechExtractionResult {
        AudioWaveformSpeechExtractionResult(
            waveform: normalizing(
                result.waveform,
                pointsPerSecond: waveformPointsPerSecond
            ),
            speech: normalizing(result.speech)
        )
    }

    static func resolve(
        for asset: AVAsset,
        audioTrack: AVAssetTrack,
        durationHint: TimeInterval,
        framesPerSecondHint: Double? = nil
    ) async -> AudioVideoAbsoluteFrameMapper {
        let assetDuration = (try? await asset.load(.duration))
            .map { FrameTimeQuantizer.seconds(from: $0) }
            ?? 0
        let targetDuration = durationHint.isFinite && durationHint > 0
            ? durationHint
            : max(0, assetDuration)
        let framesPerSecond = await resolvedFrameRate(
            for: asset,
            hint: framesPerSecondHint
        )
        let totalFrames = targetDuration > 0
            ? Int64(
                max(
                    1,
                    FrameTimeQuantizer.frameCount(
                        duration: targetDuration,
                        fps: framesPerSecond
                    )
                )
            )
            : 0

        let trackTimeRange = try? await audioTrack.load(.timeRange)
        let fallbackStart = trackTimeRange.map {
            FrameTimeQuantizer.seconds(from: $0.start)
        } ?? 0
        let fallbackEnd = trackTimeRange.map {
            FrameTimeQuantizer.seconds(from: $0.end)
        } ?? targetDuration
        let observedRange = observedPresentationRange(
            asset: asset,
            track: audioTrack
        )

        return AudioVideoAbsoluteFrameMapper(
            sourceStart: observedRange?.start ?? fallbackStart,
            sourceEnd: observedRange?.end ?? fallbackEnd,
            totalVideoFrames: totalFrames,
            framesPerSecond: framesPerSecond
        )
    }

    private static func resolvedFrameRate(
        for asset: AVAsset,
        hint: Double?
    ) async -> Double {
        if let hint, hint.isFinite, hint > 0 {
            return hint
        }
        guard let videoTrack = try? await asset.loadTracks(withMediaType: .video).first else {
            return 30
        }
        if let minimumFrameDuration = try? await videoTrack.load(.minFrameDuration),
           minimumFrameDuration.isValid,
           FrameTimeQuantizer.seconds(from: minimumFrameDuration) > 0 {
            return FrameTimeQuantizer.framesPerSecond(
                forFrameDuration: minimumFrameDuration
            )
        }
        if let nominalFrameRate = try? await videoTrack.load(.nominalFrameRate) {
            let resolved = Double(nominalFrameRate)
            if resolved.isFinite, resolved > 0 {
                return resolved
            }
        }
        return 30
    }

    private static func observedPresentationRange(
        asset: AVAsset,
        track: AVAssetTrack
    ) -> (start: TimeInterval, end: TimeInterval)? {
        guard let reader = try? AVAssetReader(asset: asset) else { return nil }
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { return nil }
        reader.add(output)
        guard reader.startReading() else { return nil }

        var firstPresentationTime: TimeInterval?
        var lastPresentationEnd: TimeInterval?

        while reader.status == .reading,
              !Task.isCancelled,
              let sampleBuffer = output.copyNextSampleBuffer() {
            autoreleasepool {
                let presentationTime = FrameTimeQuantizer.seconds(
                    from: CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
                )
                guard presentationTime.isFinite else { return }
                let sampleDuration = resolvedDuration(of: sampleBuffer)
                let presentationEnd = presentationTime + max(0, sampleDuration)
                if firstPresentationTime == nil {
                    firstPresentationTime = presentationTime
                }
                lastPresentationEnd = max(
                    lastPresentationEnd ?? presentationEnd,
                    presentationEnd
                )
            }
        }

        if Task.isCancelled {
            reader.cancelReading()
            return nil
        }
        guard let start = firstPresentationTime,
              let end = lastPresentationEnd,
              end > start else {
            return nil
        }
        return (start, end)
    }

    private static func resolvedDuration(of sampleBuffer: CMSampleBuffer) -> TimeInterval {
        let bufferDuration = FrameTimeQuantizer.seconds(
            from: CMSampleBufferGetDuration(sampleBuffer)
        )
        if bufferDuration.isFinite, bufferDuration > 0 {
            return bufferDuration
        }
        guard let formatDescription = CMSampleBufferGetFormatDescription(sampleBuffer),
              let streamDescription = CMAudioFormatDescriptionGetStreamBasicDescription(
                formatDescription
              ) else {
            return 0
        }
        let sampleRate = streamDescription.pointee.mSampleRate
        guard sampleRate.isFinite, sampleRate > 0 else { return 0 }
        return Double(CMSampleBufferGetNumSamples(sampleBuffer)) / sampleRate
    }

    private func merge(_ ranges: [WaveformSpeechRange]) -> [WaveformSpeechRange] {
        let sorted = ranges
            .filter { $0.end > $0.start }
            .sorted {
                if $0.start != $1.start { return $0.start < $1.start }
                return $0.end < $1.end
            }
        guard var current = sorted.first else { return [] }
        var merged: [WaveformSpeechRange] = []
        merged.reserveCapacity(sorted.count)

        for range in sorted.dropFirst() {
            if range.start <= current.end {
                current = WaveformSpeechRange(
                    start: current.start,
                    end: max(current.end, range.end)
                )
            } else {
                merged.append(current)
                current = range
            }
        }
        merged.append(current)
        return merged
    }
}
