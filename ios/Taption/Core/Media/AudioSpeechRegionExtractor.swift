import AVFoundation
import CoreMedia
import Foundation

struct AudioSpeechRegionExtractionResult: Equatable, Sendable {
    let speechRanges: [WaveformSpeechRange]
    let duration: TimeInterval
    let detectorLabel: String
    let detectorSource: String
}

enum AudioSpeechRegionExtractor {
    static func load(from url: URL) async -> AudioSpeechRegionExtractionResult {
        let asset = AVURLAsset(
            url: url,
            options: [AVURLAssetPreferPreciseDurationAndTimingKey: false]
        )
        return await load(from: asset)
    }

    static func load(from asset: AVAsset) async -> AudioSpeechRegionExtractionResult {
        let fallback = AudioSpeechRegionExtractionResult(
            speechRanges: [],
            duration: 0,
            detectorLabel: VoiceInputWebRTCVADBackend.defaultDetectorLabel,
            detectorSource: VoiceInputWebRTCVADBackend.detectorSource
        )

        do {
            let duration = max(try await asset.load(.duration).seconds, 0)
            let tracks = try await asset.loadTracks(withMediaType: .audio)
            guard let track = tracks.first, duration > 0 else {
                return AudioSpeechRegionExtractionResult(
                    speechRanges: [],
                    duration: duration,
                    detectorLabel: fallback.detectorLabel,
                    detectorSource: fallback.detectorSource
                )
            }
            return try readSpeechRanges(from: asset, track: track, duration: duration)
        } catch {
            return fallback
        }
    }

    static func detectSpeechRanges(
        fromMonoPCMInt16 samples: [Int16],
        sampleRate: Int,
        mode: Int = VoiceInputWebRTCVADBackend.defaultMode,
        frameDurationMilliseconds: Int = VoiceInputWebRTCVADBackend.defaultFrameDurationMilliseconds,
        minimumSpeechDuration: TimeInterval = 0.18,
        silenceHoldDuration: TimeInterval = 0.28,
        leadingPadding: TimeInterval = 0.06,
        trailingPadding: TimeInterval = 0.10
    ) throws -> AudioSpeechRegionExtractionResult {
        let preferredSampleRate = VoiceInputWebRTCVADBackend.preferredSampleRate(for: Double(sampleRate))
        let detectorSamples = sampleRate == preferredSampleRate
            ? samples
            : resampleMonoInt16(samples, fromSampleRate: sampleRate, toSampleRate: preferredSampleRate)

        let detector = try VoiceInputWebRTCVADStream(
            sampleRate: preferredSampleRate,
            mode: mode,
            detectorLabel: VoiceInputWebRTCVADBackend.defaultDetectorLabel,
            detectorSource: VoiceInputWebRTCVADBackend.detectorSource,
            frameDurationMilliseconds: frameDurationMilliseconds,
            minimumSpeechDuration: minimumSpeechDuration,
            silenceHoldDuration: silenceHoldDuration,
            leadingPadding: leadingPadding,
            trailingPadding: trailingPadding
        )

        let segments = try detector.consume(samples: detectorSamples) + detector.finalize(
            at: Double(detectorSamples.count) / Double(preferredSampleRate)
        )
        let duration = Double(samples.count) / Double(max(1, sampleRate))
        return AudioSpeechRegionExtractionResult(
            speechRanges: normalizeSpeechRanges(from: segments, durationLimit: duration),
            duration: duration,
            detectorLabel: detector.detectorLabel,
            detectorSource: detector.detectorSource
        )
    }

    static func downmixInterleavedInt16ToMono(
        _ samples: UnsafeBufferPointer<Int16>,
        channelCount: Int
    ) -> [Int16] {
        let resolvedChannelCount = max(1, channelCount)
        guard resolvedChannelCount > 1 else {
            return Array(samples)
        }

        let frameCount = samples.count / resolvedChannelCount
        guard frameCount > 0 else { return [] }

        var mono: [Int16] = []
        mono.reserveCapacity(frameCount)

        for frameIndex in 0..<frameCount {
            let baseIndex = frameIndex * resolvedChannelCount
            var sum = Int32(0)
            for channelOffset in 0..<resolvedChannelCount {
                sum += Int32(samples[baseIndex + channelOffset])
            }
            let averaged = sum / Int32(resolvedChannelCount)
            mono.append(Int16(clamping: averaged))
        }
        return mono
    }

    static func resampleMonoInt16(
        _ samples: [Int16],
        fromSampleRate: Int,
        toSampleRate: Int
    ) -> [Int16] {
        guard !samples.isEmpty,
              fromSampleRate > 0,
              toSampleRate > 0 else {
            return []
        }
        guard fromSampleRate != toSampleRate else {
            return samples
        }

        let sourceCount = samples.count
        let targetCount = max(
            1,
            Int((Double(sourceCount) * Double(toSampleRate) / Double(fromSampleRate)).rounded())
        )
        guard sourceCount > 1, targetCount > 1 else {
            return [samples[0]]
        }

        let step = Double(sourceCount - 1) / Double(targetCount - 1)
        var output: [Int16] = []
        output.reserveCapacity(targetCount)

        for targetIndex in 0..<targetCount {
            let sourcePosition = Double(targetIndex) * step
            let lowerIndex = Int(sourcePosition.rounded(.down))
            let upperIndex = min(sourceCount - 1, lowerIndex + 1)
            let fraction = sourcePosition - Double(lowerIndex)
            let lower = Double(samples[lowerIndex])
            let upper = Double(samples[upperIndex])
            let interpolated = lower + ((upper - lower) * fraction)
            output.append(Int16(clamping: Int(interpolated.rounded())))
        }

        return output
    }

    static func normalizeSpeechRanges(
        from segments: [VoiceInputVADSegment],
        durationLimit: TimeInterval? = nil
    ) -> [WaveformSpeechRange] {
        let limit = durationLimit.map { max(0, $0) }
        let sorted = segments
            .map { segment in
                let start = max(0, segment.startTime)
                let unclampedEnd = max(start, segment.endTime)
                let end = limit.map { min(unclampedEnd, $0) } ?? unclampedEnd
                return WaveformSpeechRange(start: start, end: end)
            }
            .filter { $0.end > $0.start }
            .sorted { lhs, rhs in
                if lhs.start != rhs.start { return lhs.start < rhs.start }
                return lhs.end < rhs.end
            }

        guard var current = sorted.first else { return [] }
        var merged: [WaveformSpeechRange] = []
        merged.reserveCapacity(sorted.count)

        for range in sorted.dropFirst() {
            if range.start <= current.end {
                current = WaveformSpeechRange(start: current.start, end: max(current.end, range.end))
            } else {
                merged.append(current)
                current = range
            }
        }
        merged.append(current)
        return merged
    }

    private static func readSpeechRanges(
        from asset: AVAsset,
        track: AVAssetTrack,
        duration: TimeInterval
    ) throws -> AudioSpeechRegionExtractionResult {
        let reader = try AVAssetReader(asset: asset)
        var exceptionMessage: NSString?
        guard let output = AISSAssetReaderOutputFactory.trackOutput(
            for: track,
            outputSettings: AudioWaveformExtractor.pcmOutputSettings(),
            exceptionMessage: &exceptionMessage
        ) else {
            return AudioSpeechRegionExtractionResult(
                speechRanges: [],
                duration: duration,
                detectorLabel: VoiceInputWebRTCVADBackend.defaultDetectorLabel,
                detectorSource: VoiceInputWebRTCVADBackend.detectorSource
            )
        }
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else {
            return AudioSpeechRegionExtractionResult(
                speechRanges: [],
                duration: duration,
                detectorLabel: VoiceInputWebRTCVADBackend.defaultDetectorLabel,
                detectorSource: VoiceInputWebRTCVADBackend.detectorSource
            )
        }

        reader.add(output)
        guard reader.startReading() else {
            return AudioSpeechRegionExtractionResult(
                speechRanges: [],
                duration: duration,
                detectorLabel: VoiceInputWebRTCVADBackend.defaultDetectorLabel,
                detectorSource: VoiceInputWebRTCVADBackend.detectorSource
            )
        }

        var detector: VoiceInputWebRTCVADStream?
        var detectedSegments: [VoiceInputVADSegment] = []

        while reader.status == .reading, !Task.isCancelled, let sampleBuffer = output.copyNextSampleBuffer() {
            let prepared = try prepareDetectorSamples(from: sampleBuffer, existingDetector: detector)
            detector = prepared.detector
            if !prepared.samples.isEmpty {
                detectedSegments.append(contentsOf: try prepared.detector.consume(samples: prepared.samples))
            }
        }

        if Task.isCancelled {
            reader.cancelReading()
            return AudioSpeechRegionExtractionResult(
                speechRanges: [],
                duration: duration,
                detectorLabel: detector?.detectorLabel ?? VoiceInputWebRTCVADBackend.defaultDetectorLabel,
                detectorSource: detector?.detectorSource ?? VoiceInputWebRTCVADBackend.detectorSource
            )
        }

        if let detector {
            detectedSegments.append(contentsOf: try detector.finalize(at: duration))
        }

        return AudioSpeechRegionExtractionResult(
            speechRanges: normalizeSpeechRanges(from: detectedSegments, durationLimit: duration),
            duration: duration,
            detectorLabel: detector?.detectorLabel ?? VoiceInputWebRTCVADBackend.defaultDetectorLabel,
            detectorSource: detector?.detectorSource ?? VoiceInputWebRTCVADBackend.detectorSource
        )
    }

    private static func prepareDetectorSamples(
        from sampleBuffer: CMSampleBuffer,
        existingDetector: VoiceInputWebRTCVADStream?
    ) throws -> (samples: [Int16], detector: VoiceInputWebRTCVADStream) {
        guard let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) else {
            throw VoiceInputWebRTCVADStreamError.invalidFrame
        }

        var length = 0
        var totalLength = 0
        var dataPointer: UnsafeMutablePointer<CChar>? = nil

        let status = CMBlockBufferGetDataPointer(
            blockBuffer,
            atOffset: 0,
            lengthAtOffsetOut: &length,
            totalLengthOut: &totalLength,
            dataPointerOut: &dataPointer
        )

        guard status == noErr,
              let rawPointer = dataPointer,
              totalLength >= MemoryLayout<Int16>.size else {
            throw VoiceInputWebRTCVADStreamError.invalidFrame
        }

        let sampleRate = Self.sampleRate(for: sampleBuffer)
        let preferredSampleRate = existingDetector?.sampleRate
            ?? VoiceInputWebRTCVADBackend.preferredSampleRate(for: sampleRate)
        let resolvedDetector: VoiceInputWebRTCVADStream
        if let existingDetector {
            resolvedDetector = existingDetector
        } else {
            resolvedDetector = try VoiceInputWebRTCVADStream(sampleRate: preferredSampleRate)
        }
        let channelCount = max(1, Self.channelCount(for: sampleBuffer))

        let monoSamples: [Int16] = rawPointer.withMemoryRebound(
            to: Int16.self,
            capacity: totalLength / MemoryLayout<Int16>.size
        ) { samples in
            let bufferPointer = UnsafeBufferPointer(
                start: samples,
                count: totalLength / MemoryLayout<Int16>.size
            )
            return downmixInterleavedInt16ToMono(bufferPointer, channelCount: channelCount)
        }

        let preparedSamples: [Int16]
        if Int(sampleRate.rounded()) == preferredSampleRate {
            preparedSamples = monoSamples
        } else {
            preparedSamples = resampleMonoInt16(
                monoSamples,
                fromSampleRate: max(1, Int(sampleRate.rounded())),
                toSampleRate: preferredSampleRate
            )
        }

        return (preparedSamples, resolvedDetector)
    }

    private static func sampleRate(for sampleBuffer: CMSampleBuffer) -> Double {
        guard
            let formatDescription = CMSampleBufferGetFormatDescription(sampleBuffer),
            let streamDescription = CMAudioFormatDescriptionGetStreamBasicDescription(formatDescription)
        else {
            return Double(WaveformPeaks.sampleRate)
        }
        return streamDescription.pointee.mSampleRate
    }

    private static func channelCount(for sampleBuffer: CMSampleBuffer) -> Int {
        guard
            let formatDescription = CMSampleBufferGetFormatDescription(sampleBuffer),
            let streamDescription = CMAudioFormatDescriptionGetStreamBasicDescription(formatDescription)
        else {
            return 1
        }
        return max(1, Int(streamDescription.pointee.mChannelsPerFrame))
    }
}
