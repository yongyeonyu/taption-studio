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
    private enum OfflineVADTuning {
        nonisolated static let defaults = WaveformVADSensitivitySettings.default
        nonisolated static let preferredSampleRate = 16_000
    }

    static func load(
        from url: URL,
        sensitivitySettings: WaveformVADSensitivitySettings = OfflineVADTuning.defaults
    ) async -> AudioSpeechRegionExtractionResult {
        let asset = AVURLAsset(
            url: url,
            options: [AVURLAssetPreferPreciseDurationAndTimingKey: false]
        )
        return await load(from: asset, sensitivitySettings: sensitivitySettings)
    }

    static func load(
        from asset: AVAsset,
        sensitivitySettings: WaveformVADSensitivitySettings = OfflineVADTuning.defaults
    ) async -> AudioSpeechRegionExtractionResult {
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
            return try readSpeechRanges(
                from: asset,
                track: track,
                duration: duration,
                sensitivitySettings: sensitivitySettings.normalized
            )
        } catch {
            return fallback
        }
    }

    static func detectSpeechRanges(
        fromMonoPCMInt16 samples: [Int16],
        sampleRate: Int,
        sensitivitySettings: WaveformVADSensitivitySettings = OfflineVADTuning.defaults
    ) throws -> AudioSpeechRegionExtractionResult {
        let resolvedSettings = sensitivitySettings.normalized
        let preferredSampleRate = OfflineVADTuning.preferredSampleRate
        let detectorSamples = sampleRate == preferredSampleRate
            ? samples
            : resampleMonoInt16(samples, fromSampleRate: sampleRate, toSampleRate: preferredSampleRate)

        let detector = try VoiceInputWebRTCVADStream(
            sampleRate: preferredSampleRate,
            mode: resolvedSettings.mode,
            detectorLabel: VoiceInputWebRTCVADBackend.defaultDetectorLabel,
            detectorSource: VoiceInputWebRTCVADBackend.detectorSource,
            frameDurationMilliseconds: resolvedSettings.frameDurationMilliseconds,
            minimumSpeechDuration: resolvedSettings.minimumSpeechDuration,
            silenceHoldDuration: resolvedSettings.silenceHoldDuration,
            leadingPadding: resolvedSettings.leadingPadding,
            trailingPadding: resolvedSettings.trailingPadding
        )

        let segments = try detector.consume(samples: detectorSamples) + detector.finalize(
            at: Double(detectorSamples.count) / Double(preferredSampleRate)
        )
        let duration = Double(samples.count) / Double(max(1, sampleRate))
        let vadRanges = normalizeSpeechRanges(
            from: segments,
            durationLimit: duration,
            mergeGapTolerance: resolvedSettings.mergeGapTolerance
        )
        let energyRanges = detectEnergySpeechRanges(
            fromMonoPCMInt16: detectorSamples,
            sampleRate: preferredSampleRate,
            sensitivitySettings: resolvedSettings
        )
        return AudioSpeechRegionExtractionResult(
            speechRanges: refineSpeechRanges(
                vadRanges: vadRanges,
                energyRanges: energyRanges,
                durationLimit: duration,
                sensitivitySettings: resolvedSettings
            ),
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
        durationLimit: TimeInterval? = nil,
        mergeGapTolerance: TimeInterval = 0
    ) -> [WaveformSpeechRange] {
        let limit = durationLimit.map { max(0, $0) }
        let resolvedMergeGapTolerance = max(0, mergeGapTolerance)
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
            if range.start <= current.end + resolvedMergeGapTolerance {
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
        duration: TimeInterval,
        sensitivitySettings: WaveformVADSensitivitySettings
    ) throws -> AudioSpeechRegionExtractionResult {
        let reader = try AVAssetReader(asset: asset)
        var exceptionMessage: NSString?
        guard let output = AISSAssetReaderOutputFactory.trackOutput(
            for: track,
            outputSettings: speechPCMOutputSettings(),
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
        var detectorSamples: [Int16] = []
        var detectorSampleRate: Int?

        while reader.status == .reading, !Task.isCancelled, let sampleBuffer = output.copyNextSampleBuffer() {
            let prepared = try prepareDetectorSamples(
                from: sampleBuffer,
                existingDetector: detector,
                sensitivitySettings: sensitivitySettings
            )
            detector = prepared.detector
            if !prepared.samples.isEmpty {
                detectorSamples.append(contentsOf: prepared.samples)
                detectorSampleRate = prepared.detector.sampleRate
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

        let vadRanges = normalizeSpeechRanges(
            from: detectedSegments,
            durationLimit: duration,
            mergeGapTolerance: sensitivitySettings.mergeGapTolerance
        )
        let energyRanges: [WaveformSpeechRange]
        if let detectorSampleRate, !detectorSamples.isEmpty {
            energyRanges = detectEnergySpeechRanges(
                fromMonoPCMInt16: detectorSamples,
                sampleRate: detectorSampleRate,
                sensitivitySettings: sensitivitySettings
            )
        } else {
            energyRanges = []
        }

        return AudioSpeechRegionExtractionResult(
            speechRanges: refineSpeechRanges(
                vadRanges: vadRanges,
                energyRanges: energyRanges,
                durationLimit: duration,
                sensitivitySettings: sensitivitySettings
            ),
            duration: duration,
            detectorLabel: detector?.detectorLabel ?? VoiceInputWebRTCVADBackend.defaultDetectorLabel,
            detectorSource: detector?.detectorSource ?? VoiceInputWebRTCVADBackend.detectorSource
        )
    }

    private static func speechPCMOutputSettings() -> [String: Any] {
        var settings = AudioWaveformExtractor.pcmOutputSettings()
        settings[AVSampleRateKey] = OfflineVADTuning.preferredSampleRate
        settings[AVNumberOfChannelsKey] = 1
        return settings
    }

    static func refineSpeechRanges(
        vadRanges: [WaveformSpeechRange],
        energyRanges: [WaveformSpeechRange],
        durationLimit: TimeInterval,
        sensitivitySettings: WaveformVADSensitivitySettings = OfflineVADTuning.defaults
    ) -> [WaveformSpeechRange] {
        guard !vadRanges.isEmpty else { return [] }
        guard !energyRanges.isEmpty else { return vadRanges }
        let intersections = intersectSpeechRanges(
            vadRanges,
            with: energyRanges,
            minimumIntersectionDuration: sensitivitySettings.minimumIntersectionDuration
        )
        return intersections.isEmpty ? energyRanges : intersections
    }

    static func detectEnergySpeechRanges(
        fromMonoPCMInt16 samples: [Int16],
        sampleRate: Int,
        sensitivitySettings: WaveformVADSensitivitySettings = OfflineVADTuning.defaults
    ) -> [WaveformSpeechRange] {
        guard !samples.isEmpty, sampleRate > 0 else { return [] }
        let resolvedSettings = sensitivitySettings.normalized
        let frameSampleCount = max(1, (sampleRate * resolvedSettings.frameDurationMilliseconds) / 1_000)
        let frameAmplitudes = collectFrameAmplitudes(samples, frameSampleCount: frameSampleCount)
        var gate = VoiceInputEnergyVADGate(
            threshold: adaptiveEnergyThreshold(frameAmplitudes, sensitivitySettings: resolvedSettings),
            minimumSpeechDuration: resolvedSettings.energyMinimumSpeechDuration,
            silenceHoldDuration: resolvedSettings.energySilenceHoldDuration,
            leadingPadding: resolvedSettings.energyLeadingPadding,
            trailingPadding: resolvedSettings.energyTrailingPadding
        )
        var segments: [VoiceInputVADSegment] = []
        segments.reserveCapacity(max(1, samples.count / frameSampleCount))
        var processedSamples = 0

        while processedSamples < samples.count {
            let remaining = samples.count - processedSamples
            let currentFrameCount = min(frameSampleCount, remaining)
            let frame = samples[processedSamples..<(processedSamples + currentFrameCount)]
            let amplitude = rootMeanSquareAmplitude(frame)
            let startTime = Double(processedSamples) / Double(sampleRate)
            let endTime = Double(processedSamples + currentFrameCount) / Double(sampleRate)
            if let segment = gate.consume(
                amplitude: amplitude,
                bufferStartTime: startTime,
                bufferEndTime: endTime,
                detectorSource: "energy_gate"
            ) {
                segments.append(segment)
            }
            processedSamples += currentFrameCount
        }

        if let finalSegment = gate.finalize(
            at: Double(samples.count) / Double(sampleRate),
            detectorSource: "energy_gate"
        ) {
            segments.append(finalSegment)
        }

        return normalizeSpeechRanges(
            from: segments,
            durationLimit: Double(samples.count) / Double(sampleRate),
            mergeGapTolerance: resolvedSettings.mergeGapTolerance
        )
    }

    private static func rootMeanSquareAmplitude(_ samples: ArraySlice<Int16>) -> Float {
        guard !samples.isEmpty else { return 0 }
        var sumSquares: Double = 0
        for sample in samples {
            let normalized = Double(sample) / Double(Int16.max)
            sumSquares += normalized * normalized
        }
        return Float((sumSquares / Double(samples.count)).squareRoot())
    }

    private static func collectFrameAmplitudes(
        _ samples: [Int16],
        frameSampleCount: Int
    ) -> [Float] {
        guard !samples.isEmpty, frameSampleCount > 0 else { return [] }
        var amplitudes: [Float] = []
        amplitudes.reserveCapacity(max(1, samples.count / frameSampleCount))
        var processedSamples = 0
        while processedSamples < samples.count {
            let remaining = samples.count - processedSamples
            let currentFrameCount = min(frameSampleCount, remaining)
            let frame = samples[processedSamples..<(processedSamples + currentFrameCount)]
            amplitudes.append(rootMeanSquareAmplitude(frame))
            processedSamples += currentFrameCount
        }
        return amplitudes
    }

    private static func adaptiveEnergyThreshold(
        _ amplitudes: [Float],
        sensitivitySettings: WaveformVADSensitivitySettings
    ) -> Float {
        guard !amplitudes.isEmpty else { return sensitivitySettings.energyThreshold }
        let sorted = amplitudes.sorted()
        let noiseFloor = percentile(sorted, ratio: 0.35)
        let peakFloor = percentile(sorted, ratio: 0.9)
        return max(
            sensitivitySettings.energyThreshold,
            noiseFloor * sensitivitySettings.dynamicNoiseMultiplier,
            peakFloor * sensitivitySettings.dynamicPeakFactor
        )
    }

    private static func percentile(_ sortedValues: [Float], ratio: Float) -> Float {
        guard !sortedValues.isEmpty else { return 0 }
        let clampedRatio = min(max(ratio, 0), 1)
        let index = Int((Float(sortedValues.count - 1) * clampedRatio).rounded())
        return sortedValues[index]
    }

    static func intersectSpeechRanges(
        _ lhs: [WaveformSpeechRange],
        with rhs: [WaveformSpeechRange],
        minimumIntersectionDuration: TimeInterval
    ) -> [WaveformSpeechRange] {
        guard !lhs.isEmpty, !rhs.isEmpty else { return [] }
        let minimumDuration = max(0, minimumIntersectionDuration)
        var intersections: [WaveformSpeechRange] = []
        var leftIndex = 0
        var rightIndex = 0

        while leftIndex < lhs.count, rightIndex < rhs.count {
            let left = lhs[leftIndex]
            let right = rhs[rightIndex]
            let start = max(left.start, right.start)
            let end = min(left.end, right.end)
            if end - start >= minimumDuration {
                intersections.append(WaveformSpeechRange(start: start, end: end))
            }
            if left.end < right.end {
                leftIndex += 1
            } else {
                rightIndex += 1
            }
        }

        return intersections
    }

    private static func prepareDetectorSamples(
        from sampleBuffer: CMSampleBuffer,
        existingDetector: VoiceInputWebRTCVADStream?,
        sensitivitySettings: WaveformVADSensitivitySettings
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
            ?? OfflineVADTuning.preferredSampleRate
        let resolvedDetector: VoiceInputWebRTCVADStream
        if let existingDetector {
            resolvedDetector = existingDetector
        } else {
            resolvedDetector = try VoiceInputWebRTCVADStream(
                sampleRate: preferredSampleRate,
                mode: sensitivitySettings.mode,
                frameDurationMilliseconds: sensitivitySettings.frameDurationMilliseconds,
                minimumSpeechDuration: sensitivitySettings.minimumSpeechDuration,
                silenceHoldDuration: sensitivitySettings.silenceHoldDuration,
                leadingPadding: sensitivitySettings.leadingPadding,
                trailingPadding: sensitivitySettings.trailingPadding
            )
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
