@preconcurrency import AVFoundation
import CoreMedia
import Foundation

/// Maps the actual decoded audio presentation range onto the video's absolute
/// frame domain. Waveform peaks and VAD ranges must use this same transform so
/// they cannot drift apart or finish before the final video frame.
nonisolated struct AudioVideoAbsoluteFrameMapper: Equatable, Sendable {
    enum FrameRounding {
        case down
        case nearest
        case up
    }

    static let cacheSchemaComponent = "absolute_video_frame_v1"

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
        let fallbackSourceEnd = Double(resolvedFrameCount) / resolvedFPS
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
        guard totalVideoFrames > 0 else { return 0 }
        return Double(totalVideoFrames) / framesPerSecond
    }

    func targetFrame(
        forSourceTime sourceTime: TimeInterval,
        rounding: FrameRounding = .nearest
    ) -> Int64 {
        guard totalVideoFrames > 0, sourceDuration > 0 else { return 0 }
        let finiteSourceTime = sourceTime.isFinite ? sourceTime : sourceStart
        let fraction = max(
            0,
            min(1, (finiteSourceTime - sourceStart) / sourceDuration)
        )
        let rawFrame = fraction * Double(totalVideoFrames)
        let roundedFrame: Double
        switch rounding {
        case .down:
            roundedFrame = rawFrame.rounded(.down)
        case .nearest:
            roundedFrame = rawFrame.rounded()
        case .up:
            roundedFrame = rawFrame.rounded(.up)
        }
        return max(0, min(totalVideoFrames, Int64(roundedFrame)))
    }

    func targetTime(
        forSourceTime sourceTime: TimeInterval,
        rounding: FrameRounding = .nearest
    ) -> TimeInterval {
        Double(targetFrame(forSourceTime: sourceTime, rounding: rounding)) / framesPerSecond
    }

    func normalizing(_ result: WaveformPeakResult) -> WaveformPeakResult {
        let targetDuration = videoDuration
        guard targetDuration > 0 else {
            return WaveformPeakResult(waveform: result.waveform, duration: result.duration)
        }
        guard !result.waveform.isEmpty, result.duration.isFinite, result.duration > 0 else {
            return WaveformPeakResult(waveform: result.waveform, duration: targetDuration)
        }

        let input = result.waveform
        let inputDuration = result.duration
        let clampedSourceStart = max(0, min(inputDuration, sourceStart))
        let clampedSourceEnd = max(
            clampedSourceStart,
            min(inputDuration, sourceEnd)
        )
        guard clampedSourceEnd > clampedSourceStart else {
            return WaveformPeakResult(waveform: input, duration: targetDuration)
        }

        let pointsPerSecond = Double(input.count) / inputDuration
        let targetCount = max(1, Int((targetDuration * pointsPerSecond).rounded(.down)))
        let durationTolerance = 1 / max(framesPerSecond * 1_000, 1)
        if targetCount == input.count,
           abs(clampedSourceStart) <= durationTolerance,
           abs(clampedSourceEnd - inputDuration) <= durationTolerance,
           abs(targetDuration - inputDuration) <= durationTolerance {
            return WaveformPeakResult(waveform: input, duration: targetDuration)
        }

        let sourceSpan = clampedSourceEnd - clampedSourceStart
        let maximumInputIndex = input.count - 1
        var output = Array(repeating: Float(0), count: targetCount)

        if targetCount == 1 || maximumInputIndex == 0 {
            output[0] = input[0]
        } else {
            for targetIndex in output.indices {
                let fraction = Double(targetIndex) / Double(targetCount - 1)
                let sourceTime = clampedSourceStart + (fraction * sourceSpan)
                let sourcePosition = max(
                    0,
                    min(
                        Double(maximumInputIndex),
                        (sourceTime / inputDuration) * Double(maximumInputIndex)
                    )
                )
                let lowerIndex = Int(sourcePosition.rounded(.down))
                let upperIndex = min(maximumInputIndex, lowerIndex + 1)
                let interpolation = Float(sourcePosition - Double(lowerIndex))
                output[targetIndex] = input[lowerIndex]
                    + ((input[upperIndex] - input[lowerIndex]) * interpolation)
            }
        }

        return WaveformPeakResult(waveform: output, duration: targetDuration)
    }

    func normalizing(
        _ result: AudioSpeechRegionExtractionResult
    ) -> AudioSpeechRegionExtractionResult {
        let mappedRanges = result.speechRanges.compactMap { range -> WaveformSpeechRange? in
            let start = targetTime(forSourceTime: range.start, rounding: .down)
            let end = targetTime(forSourceTime: range.end, rounding: .up)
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
        _ result: AudioWaveformSpeechExtractionResult
    ) -> AudioWaveformSpeechExtractionResult {
        AudioWaveformSpeechExtractionResult(
            waveform: normalizing(result.waveform),
            speech: normalizing(result.speech)
        )
    }

    static func resolve(
        for asset: AVAsset,
        audioTrack: AVAssetTrack,
        durationHint: TimeInterval,
        framesPerSecondHint: Double? = nil
    ) async -> AudioVideoAbsoluteFrameMapper {
        let assetDuration = (try? await asset.load(.duration).seconds) ?? 0
        let targetDuration = durationHint.isFinite && durationHint > 0
            ? durationHint
            : max(0, assetDuration)
        let framesPerSecond = await resolvedFrameRate(
            for: asset,
            hint: framesPerSecondHint
        )
        let totalFrames = targetDuration > 0
            ? max(1, Int64((targetDuration * framesPerSecond).rounded()))
            : 0

        let trackTimeRange = try? await audioTrack.load(.timeRange)
        let fallbackStart = trackTimeRange?.start.seconds ?? 0
        let fallbackEnd = trackTimeRange?.end.seconds ?? targetDuration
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
           minimumFrameDuration.seconds.isFinite,
           minimumFrameDuration.seconds > 0 {
            return 1 / minimumFrameDuration.seconds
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
                let presentationTime = CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds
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
        let bufferDuration = CMSampleBufferGetDuration(sampleBuffer).seconds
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
