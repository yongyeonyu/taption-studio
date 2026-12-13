import AVFoundation
#if targetEnvironment(macCatalyst)
import CoreAudio
#endif
import CoreMedia
import Foundation

nonisolated struct AudioSpeechRegionExtractionResult: Equatable, Sendable {
    let speechRanges: [WaveformSpeechRange]
    let duration: TimeInterval
    let detectorLabel: String
    let detectorSource: String
    let provenance: SpeechAnalysisProvenance
    let failureDescription: String?

    init(
        speechRanges: [WaveformSpeechRange],
        duration: TimeInterval,
        detectorLabel: String,
        detectorSource: String,
        provenance: SpeechAnalysisProvenance = .legacyUnknown,
        failureDescription: String? = nil
    ) {
        self.speechRanges = speechRanges
        self.duration = duration
        self.detectorLabel = detectorLabel
        self.detectorSource = detectorSource
        self.provenance = provenance
        self.failureDescription = failureDescription
    }

    func withProvenance(_ provenance: SpeechAnalysisProvenance) -> Self {
        AudioSpeechRegionExtractionResult(
            speechRanges: speechRanges,
            duration: duration,
            detectorLabel: detectorLabel,
            detectorSource: detectorSource,
            provenance: provenance,
            failureDescription: failureDescription
        )
    }
}

nonisolated protocol AudioSpeechRegionRangeFusionStrategy: Sendable {
    var id: String { get }
    var version: String { get }

    func fuse(
        vadRanges: [WaveformSpeechRange],
        energyRanges: [WaveformSpeechRange],
        durationLimit: TimeInterval,
        sensitivitySettings: WaveformVADSensitivitySettings
    ) -> [WaveformSpeechRange]
}

private nonisolated struct LegacyWebRTCEnergyRangeFusion: AudioSpeechRegionRangeFusionStrategy {
    let id = "webrtc_energy_intersection_fallback"
    let version = "1"

    func fuse(
        vadRanges: [WaveformSpeechRange],
        energyRanges: [WaveformSpeechRange],
        durationLimit _: TimeInterval,
        sensitivitySettings: WaveformVADSensitivitySettings
    ) -> [WaveformSpeechRange] {
        guard !vadRanges.isEmpty else { return [] }
        guard !energyRanges.isEmpty else { return vadRanges }
        let intersections = AudioSpeechRegionExtractor.intersectSpeechRanges(
            vadRanges,
            with: energyRanges,
            minimumIntersectionDuration: sensitivitySettings.minimumIntersectionDuration
        )
        return intersections.isEmpty ? energyRanges : intersections
    }
}

private nonisolated struct ConservativeWebRTCDSPRangeFusion: AudioSpeechRegionRangeFusionStrategy {
    let id = "webrtc_adaptive_dsp_conservative"
    let version = "1"

    func fuse(
        vadRanges: [WaveformSpeechRange],
        energyRanges: [WaveformSpeechRange],
        durationLimit _: TimeInterval,
        sensitivitySettings: WaveformVADSensitivitySettings
    ) -> [WaveformSpeechRange] {
        guard !vadRanges.isEmpty else { return [] }
        guard !energyRanges.isEmpty else { return vadRanges }
        let intersections = AudioSpeechRegionExtractor.intersectSpeechRanges(
            vadRanges,
            with: energyRanges,
            minimumIntersectionDuration: sensitivitySettings.minimumIntersectionDuration
        )
        // Energy/ZCR is supporting evidence only. If it disagrees completely,
        // preserve the semantic WebRTC decision instead of publishing an
        // unrelated energy-only range.
        return intersections.isEmpty ? vadRanges : intersections
    }
}

nonisolated enum AudioSpeechRegionFusionStrategy: String, Codable, Sendable {
    case legacyBaselineV1 = "legacy_baseline_v1"
    case adaptiveHysteresisZCRV1 = "adaptive_hysteresis_zcr_v1"

    /// Promotion changes only after the same-fixture iPad gate passes.
    static let productionDefault = AudioSpeechRegionFusionStrategy.legacyBaselineV1

    var implementation: any AudioSpeechRegionRangeFusionStrategy {
        switch self {
        case .legacyBaselineV1:
            return LegacyWebRTCEnergyRangeFusion()
        case .adaptiveHysteresisZCRV1:
            return ConservativeWebRTCDSPRangeFusion()
        }
    }

    var energyReleaseThresholdFactor: Float {
        switch self {
        case .legacyBaselineV1: return 1
        case .adaptiveHysteresisZCRV1: return 0.65
        }
    }

    var leadingZCRSupportMaximumDuration: TimeInterval {
        switch self {
        case .legacyBaselineV1: return 0
        case .adaptiveHysteresisZCRV1: return 0.06
        }
    }

    var zcrSupportMinimum: Float { 0.08 }
    var zcrSupportMaximum: Float { 0.55 }
}

enum AudioSpeechRegionExtractor {
    private enum OfflineVADTuning {
        nonisolated static let defaults = WaveformVADSensitivitySettings.default
        nonisolated static let preferredSampleRate = 16_000
    }

    nonisolated static func detectorLabel(noiseSuppressionEnabled: Bool) -> String {
        noiseSuppressionEnabled
            ? "WebRTC VAD + APM Noise Suppression (BSD)"
            : VoiceInputWebRTCVADBackend.defaultDetectorLabel
    }

    nonisolated static func detectorSource(noiseSuppressionEnabled: Bool) -> String {
        noiseSuppressionEnabled
            ? "webrtc_vad_bsd+webrtc_apm_ns_bsd"
            : VoiceInputWebRTCVADBackend.detectorSource
    }

    nonisolated static func provenance(
        sensitivitySettings: WaveformVADSensitivitySettings,
        noiseSuppressionEnabled: Bool,
        fusionStrategy: AudioSpeechRegionFusionStrategy = .productionDefault,
        sourceFPS: Double? = nil
    ) -> SpeechAnalysisProvenance {
        let settings = sensitivitySettings.normalized
        let fusion = fusionStrategy.implementation
        var components = [
            SpeechAnalysisKnownArtifacts.libfvad,
            SpeechAnalysisKnownArtifacts.firstPartyDSP
        ]
        if noiseSuppressionEnabled {
            components.append(SpeechAnalysisKnownArtifacts.webRTCAPMNoiseSuppression)
        }
        return SpeechAnalysisProvenance(
            purpose: "vad_silence_boundaries",
            strategyID: fusion.id,
            strategyVersion: fusion.version,
            generatedByCommitSHA: BuildInfo.commitSHA,
            sourceFPS: sourceFPS,
            components: components,
            parameters: [
                SpeechAnalysisParameter(key: "apm_noise_suppression", value: noiseSuppressionEnabled ? "on" : "off"),
                SpeechAnalysisParameter(key: "energy_release_threshold_factor", value: format(fusionStrategy.energyReleaseThresholdFactor)),
                SpeechAnalysisParameter(key: "frame_duration_ms", value: String(settings.frameDurationMilliseconds)),
                SpeechAnalysisParameter(key: "leading_zcr_support_max_sec", value: format(fusionStrategy.leadingZCRSupportMaximumDuration)),
                SpeechAnalysisParameter(key: "settings_blob", value: settings.cacheKeyComponent),
                SpeechAnalysisParameter(key: "vad_mode", value: String(settings.mode)),
                SpeechAnalysisParameter(key: "zcr_support_max", value: format(fusionStrategy.zcrSupportMaximum)),
                SpeechAnalysisParameter(key: "zcr_support_min", value: format(fusionStrategy.zcrSupportMinimum))
            ]
        )
    }

    private nonisolated static func format<T: BinaryFloatingPoint>(_ value: T) -> String {
        String(Double(value))
    }

    private struct EnergyFrameAmplitudeSummary {
        let amplitudes: [Float]
        let zeroCrossingRates: [Float]
        let frameSampleCounts: [UInt16]
        let totalSampleCount: Int
    }

    private struct EnergyFrameAmplitudeAccumulator {
        let frameSampleCount: Int
        var amplitudes: [Float] = []
        var zeroCrossingRates: [Float] = []
        var frameSampleCounts: [UInt16] = []
        var partialSamples: [Int16] = []
        var totalSampleCount = 0

        init(frameSampleCount: Int, expectedFrameCapacity: Int = 0) {
            self.frameSampleCount = frameSampleCount
            let resolvedCapacity = max(0, expectedFrameCapacity)
            if resolvedCapacity > 0 {
                amplitudes.reserveCapacity(resolvedCapacity)
                zeroCrossingRates.reserveCapacity(resolvedCapacity)
                frameSampleCounts.reserveCapacity(resolvedCapacity)
            }
            partialSamples.reserveCapacity(frameSampleCount)
        }

        mutating func append(_ samples: [Int16]) {
            guard !samples.isEmpty else { return }

            var nextIndex = 0
            if !partialSamples.isEmpty {
                let needed = frameSampleCount - partialSamples.count
                let prefixCount = min(needed, samples.count)
                partialSamples.append(contentsOf: samples.prefix(prefixCount))
                nextIndex = prefixCount
                if partialSamples.count == frameSampleCount {
                    flushPartialFrame()
                }
            }

            while nextIndex + frameSampleCount <= samples.count {
                let frameEnd = nextIndex + frameSampleCount
                let frame = samples[nextIndex..<frameEnd]
                appendFrame(frame, sampleCount: frameSampleCount)
                nextIndex = frameEnd
            }

            if nextIndex < samples.count {
                partialSamples = Array(samples[nextIndex...])
            }
        }

        mutating func finalize() -> EnergyFrameAmplitudeSummary {
            if !partialSamples.isEmpty {
                appendFrame(partialSamples[...], sampleCount: partialSamples.count)
                partialSamples.removeAll(keepingCapacity: true)
            }
            return EnergyFrameAmplitudeSummary(
                amplitudes: amplitudes,
                zeroCrossingRates: zeroCrossingRates,
                frameSampleCounts: frameSampleCounts,
                totalSampleCount: totalSampleCount
            )
        }

        private mutating func flushPartialFrame() {
            appendFrame(partialSamples[...], sampleCount: partialSamples.count)
            partialSamples.removeAll(keepingCapacity: true)
        }

        private mutating func appendFrame(_ frame: ArraySlice<Int16>, sampleCount: Int) {
            guard sampleCount > 0 else { return }
            amplitudes.append(AudioSpeechRegionExtractor.rootMeanSquareAmplitude(frame))
            zeroCrossingRates.append(AudioSpeechRegionExtractor.zeroCrossingRate(frame))
            frameSampleCounts.append(UInt16(clamping: sampleCount))
            totalSampleCount += sampleCount
        }
    }

    static func load(
        from url: URL,
        framesPerSecondHint: Double? = nil,
        sensitivitySettings: WaveformVADSensitivitySettings = OfflineVADTuning.defaults,
        noiseSuppressionEnabled: Bool = false,
        fusionStrategy: AudioSpeechRegionFusionStrategy = .productionDefault,
        onProgress: (@Sendable (Double) -> Void)? = nil
    ) async -> AudioSpeechRegionExtractionResult {
        // Whisper's reusable audio is a CAF. On iOS 27 AVURLAsset can reject
        // its duration even though AVAudioFile reads the same PCM successfully.
        // Keep this path streaming so long queue items do not allocate all audio.
        if url.pathExtension.lowercased() == "caf",
           let file = try? AVAudioFile(
               forReading: url, commonFormat: .pcmFormatInt16, interleaved: true
           ) {
            return await loadPCMFile(
                file, framesPerSecondHint: framesPerSecondHint,
                sensitivitySettings: sensitivitySettings.normalized,
                noiseSuppressionEnabled: noiseSuppressionEnabled,
                fusionStrategy: fusionStrategy, onProgress: onProgress
            )
        }
        let asset = CameraProxyVideoAsset.make(
            url: url,
            options: [AVURLAssetPreferPreciseDurationAndTimingKey: false]
        )
        return await load(
            from: asset,
            framesPerSecondHint: framesPerSecondHint,
            sensitivitySettings: sensitivitySettings,
            noiseSuppressionEnabled: noiseSuppressionEnabled,
            fusionStrategy: fusionStrategy,
            onProgress: onProgress
        )
    }

    static func load(
        from asset: AVAsset,
        framesPerSecondHint: Double? = nil,
        sensitivitySettings: WaveformVADSensitivitySettings = OfflineVADTuning.defaults,
        noiseSuppressionEnabled: Bool = false,
        fusionStrategy: AudioSpeechRegionFusionStrategy = .productionDefault,
        onProgress: (@Sendable (Double) -> Void)? = nil
    ) async -> AudioSpeechRegionExtractionResult {
        let fallback = AudioSpeechRegionExtractionResult(
            speechRanges: [],
            duration: 0,
            detectorLabel: detectorLabel(noiseSuppressionEnabled: noiseSuppressionEnabled),
            detectorSource: detectorSource(noiseSuppressionEnabled: noiseSuppressionEnabled),
            provenance: provenance(
                sensitivitySettings: sensitivitySettings,
                noiseSuppressionEnabled: noiseSuppressionEnabled,
                fusionStrategy: fusionStrategy,
                sourceFPS: framesPerSecondHint
            )
        )

        var resolvedDuration: TimeInterval = 0
        do {
            // Contract 13/14: the analysed length lands on the source frame grid
            // (fail-closed to the exact raw seconds when no FPS hint is known).
            let duration = SourceDurationQuantization.resolve(
                rawDuration: FrameTimeQuantizer.seconds(
                    from: try await asset.load(.duration)
                ),
                framesPerSecondHint: framesPerSecondHint,
                reason: "speech_region"
            ).duration
            resolvedDuration = duration
            guard duration > 0 else {
                return AudioSpeechRegionExtractionResult(
                    speechRanges: [],
                    duration: duration,
                    detectorLabel: fallback.detectorLabel,
                    detectorSource: fallback.detectorSource,
                    provenance: fallback.provenance,
                    failureDescription: "invalid_media_duration"
                )
            }
            let tracks = try await asset.loadTracks(withMediaType: .audio)
            guard let track = tracks.first else {
                return AudioSpeechRegionExtractionResult(
                    speechRanges: [],
                    duration: duration,
                    detectorLabel: fallback.detectorLabel,
                    detectorSource: fallback.detectorSource,
                    provenance: fallback.provenance,
                    failureDescription: "missing_audio_track"
                )
            }
            let timelineMapper = await AudioVideoAbsoluteFrameMapper.resolve(
                for: asset,
                audioTrack: track,
                durationHint: duration,
                framesPerSecondHint: framesPerSecondHint
            )
            let result = try await readSpeechRanges(
                from: asset,
                track: track,
                duration: duration,
                sensitivitySettings: sensitivitySettings.normalized,
                noiseSuppressionEnabled: noiseSuppressionEnabled,
                fusionStrategy: fusionStrategy,
                onProgress: onProgress
            )
            let resolvedSourceFPS = timelineMapper.isFrameGridResolved
                ? timelineMapper.framesPerSecond
                : nil
            return timelineMapper.normalizing(
                result.withProvenance(result.provenance.withSourceFPS(resolvedSourceFPS))
            )
        } catch {
            return AudioSpeechRegionExtractionResult(
                speechRanges: [],
                duration: resolvedDuration,
                detectorLabel: fallback.detectorLabel,
                detectorSource: fallback.detectorSource,
                provenance: fallback.provenance,
                failureDescription: Task.isCancelled
                    ? "cancelled"
                    : "speech_region_extraction_failed"
            )
        }
    }

    private static func loadPCMFile(
        _ file: AVAudioFile,
        framesPerSecondHint: Double?,
        sensitivitySettings: WaveformVADSensitivitySettings,
        noiseSuppressionEnabled: Bool,
        fusionStrategy: AudioSpeechRegionFusionStrategy,
        onProgress: (@Sendable (Double) -> Void)?
    ) async -> AudioSpeechRegionExtractionResult {
        let sampleRate = Int(file.processingFormat.sampleRate.rounded())
        let channelCount = Int(file.processingFormat.channelCount)
        let duration = sampleRate > 0
            ? SourceDurationQuantization.resolve(
                rawDuration: Double(file.length) / Double(sampleRate),
                framesPerSecondHint: framesPerSecondHint,
                reason: "speech_region"
            ).duration
            : 0
        let analysisProvenance = provenance(
            sensitivitySettings: sensitivitySettings,
            noiseSuppressionEnabled: noiseSuppressionEnabled,
            fusionStrategy: fusionStrategy,
            sourceFPS: framesPerSecondHint
        )
        func failure(_ reason: String) -> AudioSpeechRegionExtractionResult {
            AudioSpeechRegionExtractionResult(
                speechRanges: [], duration: duration,
                detectorLabel: detectorLabel(noiseSuppressionEnabled: noiseSuppressionEnabled),
                detectorSource: detectorSource(noiseSuppressionEnabled: noiseSuppressionEnabled),
                provenance: analysisProvenance, failureDescription: reason
            )
        }
        guard duration > 0 else { return failure("invalid_media_duration") }
        guard (8_000...192_000).contains(sampleRate),
              (1...8).contains(channelCount),
              file.processingFormat.isInterleaved else {
            return failure("unsupported_audio_format")
        }

        do {
            // One source second per read keeps resampling drift and peak memory
            // bounded. The common 16-kHz mono cache is passed through unchanged.
            guard let buffer = AVAudioPCMBuffer(
                pcmFormat: file.processingFormat,
                frameCapacity: AVAudioFrameCount(sampleRate)
            ) else { return failure("audio_buffer_unavailable") }
            let preferredRate = OfflineVADTuning.preferredSampleRate
            let detector = try VoiceInputWebRTCVADStream(
                sampleRate: preferredRate, mode: sensitivitySettings.mode,
                detectorLabel: detectorLabel(noiseSuppressionEnabled: noiseSuppressionEnabled),
                detectorSource: detectorSource(noiseSuppressionEnabled: noiseSuppressionEnabled),
                frameDurationMilliseconds: sensitivitySettings.frameDurationMilliseconds,
                minimumSpeechDuration: sensitivitySettings.minimumSpeechDuration,
                silenceHoldDuration: sensitivitySettings.silenceHoldDuration,
                leadingPadding: sensitivitySettings.leadingPadding,
                trailingPadding: sensitivitySettings.trailingPadding
            )
            let noiseSuppressor = noiseSuppressionEnabled
                ? try WebRTCAPMNoiseSuppressor(sampleRate: preferredRate) : nil
            let energyFrameSampleCount = max(
                1, preferredRate * sensitivitySettings.frameDurationMilliseconds / 1_000
            )
            var energy = EnergyFrameAmplitudeAccumulator(
                frameSampleCount: energyFrameSampleCount,
                expectedFrameCapacity: max(1, Int((duration * Double(preferredRate)
                    / Double(energyFrameSampleCount)).rounded(.up)) + 1)
            )
            var segments: [VoiceInputVADSegment] = []
            var processedDuration = 0.0
            var progressState = WaveformProgressPublishState(
                startUptime: ProcessInfo.processInfo.systemUptime
            )
            while file.framePosition < file.length {
                try Task.checkCancellation()
                try await BackgroundAnalysisCheckpointPolicy.checkpoint()
                let remaining = file.length - file.framePosition
                try file.read(into: buffer, frameCount: AVAudioFrameCount(
                    min(Int64(sampleRate), remaining)
                ))
                let received = Int(buffer.frameLength)
                guard received > 0,
                      let pointer = UnsafeMutableAudioBufferListPointer(buffer.mutableAudioBufferList)
                        .first?.mData?.assumingMemoryBound(to: Int16.self) else {
                    return failure("audio_read_failed")
                }
                let raw = UnsafeBufferPointer(start: pointer, count: received * channelCount)
                let mono = downmixInterleavedInt16ToMono(raw, channelCount: channelCount)
                let prepared = sampleRate == preferredRate ? mono : resampleMonoInt16(
                    mono, fromSampleRate: sampleRate, toSampleRate: preferredRate
                )
                let processed = try noiseSuppressor?.append(prepared) ?? prepared
                if !processed.isEmpty {
                    energy.append(processed)
                    segments.append(contentsOf: try detector.consume(samples: processed))
                }
                processedDuration += Double(prepared.count) / Double(preferredRate)
                publishProgressIfNeeded(
                    processedDuration: processedDuration, duration: duration,
                    progressPublishState: &progressState, onProgress: onProgress
                )
            }
            try Task.checkCancellation()
            if let trailing = try noiseSuppressor?.finalize(), !trailing.isEmpty {
                energy.append(trailing)
                segments.append(contentsOf: try detector.consume(samples: trailing))
            }
            segments.append(contentsOf: try detector.finalize(at: duration))
            let vadRanges = normalizeSpeechRanges(
                from: segments, durationLimit: duration,
                mergeGapTolerance: sensitivitySettings.mergeGapTolerance
            )
            let energyRanges = detectEnergySpeechRanges(
                from: energy.finalize(), sampleRate: preferredRate,
                sensitivitySettings: sensitivitySettings, fusionStrategy: fusionStrategy
            )
            return AudioSpeechRegionExtractionResult(
                speechRanges: refineSpeechRanges(
                    vadRanges: vadRanges, energyRanges: energyRanges,
                    durationLimit: duration, sensitivitySettings: sensitivitySettings,
                    fusionStrategy: fusionStrategy
                ),
                duration: duration, detectorLabel: detector.detectorLabel,
                detectorSource: detector.detectorSource, provenance: analysisProvenance
            )
        } catch {
            return failure(Task.isCancelled ? "cancelled" : "speech_region_extraction_failed")
        }
    }

    static func detectSpeechRanges(
        fromMonoPCMInt16 samples: [Int16],
        sampleRate: Int,
        durationLimit: TimeInterval? = nil,
        sensitivitySettings: WaveformVADSensitivitySettings = OfflineVADTuning.defaults,
        noiseSuppressionEnabled: Bool = false,
        fusionStrategy: AudioSpeechRegionFusionStrategy = .productionDefault
    ) throws -> AudioSpeechRegionExtractionResult {
        let resolvedSettings = sensitivitySettings.normalized
        let preferredSampleRate = OfflineVADTuning.preferredSampleRate
        let resampledDetectorSamples = sampleRate == preferredSampleRate
            ? samples
            : resampleMonoInt16(samples, fromSampleRate: sampleRate, toSampleRate: preferredSampleRate)
        let detectorSamples = noiseSuppressionEnabled
            ? try WebRTCAPMNoiseSuppressor.process(
                resampledDetectorSamples,
                sampleRate: preferredSampleRate
            )
            : resampledDetectorSamples

        let detector = try VoiceInputWebRTCVADStream(
            sampleRate: preferredSampleRate,
            mode: resolvedSettings.mode,
            detectorLabel: detectorLabel(noiseSuppressionEnabled: noiseSuppressionEnabled),
            detectorSource: detectorSource(noiseSuppressionEnabled: noiseSuppressionEnabled),
            frameDurationMilliseconds: resolvedSettings.frameDurationMilliseconds,
            minimumSpeechDuration: resolvedSettings.minimumSpeechDuration,
            silenceHoldDuration: resolvedSettings.silenceHoldDuration,
            leadingPadding: resolvedSettings.leadingPadding,
            trailingPadding: resolvedSettings.trailingPadding
        )

        let segments = try detector.consume(samples: detectorSamples) + detector.finalize(
            at: max(
                durationLimit ?? 0,
                Double(detectorSamples.count) / Double(preferredSampleRate)
            )
        )
        let duration = max(
            durationLimit ?? 0,
            Double(samples.count) / Double(max(1, sampleRate))
        )
        let vadRanges = normalizeSpeechRanges(
            from: segments,
            durationLimit: duration,
            mergeGapTolerance: resolvedSettings.mergeGapTolerance
        )
        let energyRanges = detectEnergySpeechRanges(
            from: collectFrameAmplitudeSummary(
                detectorSamples,
                frameSampleCount: max(
                    1,
                    (preferredSampleRate * resolvedSettings.frameDurationMilliseconds) / 1_000
                )
            ),
            sampleRate: preferredSampleRate,
            sensitivitySettings: resolvedSettings,
            fusionStrategy: fusionStrategy
        )
        return AudioSpeechRegionExtractionResult(
            speechRanges: refineSpeechRanges(
                vadRanges: vadRanges,
                energyRanges: energyRanges,
                durationLimit: duration,
                sensitivitySettings: resolvedSettings,
                fusionStrategy: fusionStrategy
            ),
            duration: duration,
            detectorLabel: detector.detectorLabel,
            detectorSource: detector.detectorSource,
            provenance: provenance(
                sensitivitySettings: resolvedSettings,
                noiseSuppressionEnabled: noiseSuppressionEnabled,
                fusionStrategy: fusionStrategy
            )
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
        sensitivitySettings: WaveformVADSensitivitySettings,
        noiseSuppressionEnabled: Bool,
        fusionStrategy: AudioSpeechRegionFusionStrategy,
        onProgress: (@Sendable (Double) -> Void)? = nil
    ) async throws -> AudioSpeechRegionExtractionResult {
        let analysisProvenance = provenance(
            sensitivitySettings: sensitivitySettings,
            noiseSuppressionEnabled: noiseSuppressionEnabled,
            fusionStrategy: fusionStrategy
        )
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
                detectorLabel: detectorLabel(noiseSuppressionEnabled: noiseSuppressionEnabled),
                detectorSource: detectorSource(noiseSuppressionEnabled: noiseSuppressionEnabled),
                provenance: analysisProvenance,
                failureDescription: "asset_reader_output_unavailable"
            )
        }
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else {
            return AudioSpeechRegionExtractionResult(
                speechRanges: [],
                duration: duration,
                detectorLabel: detectorLabel(noiseSuppressionEnabled: noiseSuppressionEnabled),
                detectorSource: detectorSource(noiseSuppressionEnabled: noiseSuppressionEnabled),
                provenance: analysisProvenance,
                failureDescription: "asset_reader_output_rejected"
            )
        }

        reader.add(output)
        guard reader.startReading() else {
            return AudioSpeechRegionExtractionResult(
                speechRanges: [],
                duration: duration,
                detectorLabel: detectorLabel(noiseSuppressionEnabled: noiseSuppressionEnabled),
                detectorSource: detectorSource(noiseSuppressionEnabled: noiseSuppressionEnabled),
                provenance: analysisProvenance,
                failureDescription: "asset_reader_start_failed"
            )
        }

        var detector: VoiceInputWebRTCVADStream?
        let noiseSuppressor = noiseSuppressionEnabled
            ? try WebRTCAPMNoiseSuppressor(sampleRate: OfflineVADTuning.preferredSampleRate)
            : nil
        var detectedSegments: [VoiceInputVADSegment] = []
        var detectorSampleRate: Int?
        let energyFrameSampleCount = max(
            1,
            (OfflineVADTuning.preferredSampleRate * sensitivitySettings.frameDurationMilliseconds) / 1_000
        )
        let expectedEnergyFrameCapacity = max(
            1,
            Int((duration * Double(OfflineVADTuning.preferredSampleRate) / Double(energyFrameSampleCount)).rounded(.up)) + 1
        )
        var energyFrameAccumulator = EnergyFrameAmplitudeAccumulator(
            frameSampleCount: energyFrameSampleCount,
            expectedFrameCapacity: expectedEnergyFrameCapacity
        )
        detectedSegments.reserveCapacity(max(16, expectedEnergyFrameCapacity / 4))
        var processedDuration: TimeInterval = 0
        var progressPublishState = WaveformProgressPublishState(
            startUptime: ProcessInfo.processInfo.systemUptime
        )

        var processedBufferCount = 0
        while reader.status == .reading, !Task.isCancelled, let sampleBuffer = output.copyNextSampleBuffer() {
            processedBufferCount += 1
            if BackgroundAnalysisInteractionGate.shared.isInteractionActive
                || processedBufferCount.isMultiple(of: 8) {
                try await BackgroundAnalysisCheckpointPolicy.checkpoint()
            }
            try autoreleasepool {
                let prepared = try prepareDetectorSamples(
                    from: sampleBuffer,
                    existingDetector: detector,
                    sensitivitySettings: sensitivitySettings,
                    noiseSuppressionEnabled: noiseSuppressionEnabled
                )
                detector = prepared.detector
                detectorSampleRate = prepared.detector.sampleRate
                let processedSamples = try noiseSuppressor?.append(prepared.samples) ?? prepared.samples
                if !processedSamples.isEmpty {
                    energyFrameAccumulator.append(processedSamples)
                    detectedSegments.append(contentsOf: try prepared.detector.consume(samples: processedSamples))
                }
                if !prepared.samples.isEmpty {
                    processedDuration += Double(prepared.samples.count) / Double(prepared.detector.sampleRate)
                    publishProgressIfNeeded(
                        processedDuration: processedDuration,
                        duration: duration,
                        progressPublishState: &progressPublishState,
                        onProgress: onProgress
                    )
                }
            }
        }

        if Task.isCancelled {
            reader.cancelReading()
            return AudioSpeechRegionExtractionResult(
                speechRanges: [],
                duration: duration,
                detectorLabel: detector?.detectorLabel ?? detectorLabel(noiseSuppressionEnabled: noiseSuppressionEnabled),
                detectorSource: detector?.detectorSource ?? detectorSource(noiseSuppressionEnabled: noiseSuppressionEnabled),
                provenance: analysisProvenance,
                failureDescription: "cancelled"
            )
        }

        guard reader.status != .failed else {
            return AudioSpeechRegionExtractionResult(
                speechRanges: [],
                duration: duration,
                detectorLabel: detector?.detectorLabel ?? detectorLabel(noiseSuppressionEnabled: noiseSuppressionEnabled),
                detectorSource: detector?.detectorSource ?? detectorSource(noiseSuppressionEnabled: noiseSuppressionEnabled),
                provenance: analysisProvenance,
                failureDescription: "asset_reader_failed"
            )
        }

        if let trailingSamples = try noiseSuppressor?.finalize(),
           !trailingSamples.isEmpty,
           let detector {
            energyFrameAccumulator.append(trailingSamples)
            detectedSegments.append(contentsOf: try detector.consume(samples: trailingSamples))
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
        let energyFrameSummary = energyFrameAccumulator.finalize()
        if let detectorSampleRate, !energyFrameSummary.amplitudes.isEmpty {
            energyRanges = detectEnergySpeechRanges(
                from: energyFrameSummary,
                sampleRate: detectorSampleRate,
                sensitivitySettings: sensitivitySettings,
                fusionStrategy: fusionStrategy
            )
        } else {
            energyRanges = []
        }

        return AudioSpeechRegionExtractionResult(
            speechRanges: refineSpeechRanges(
                vadRanges: vadRanges,
                energyRanges: energyRanges,
                durationLimit: duration,
                sensitivitySettings: sensitivitySettings,
                fusionStrategy: fusionStrategy
            ),
            duration: duration,
            detectorLabel: detector?.detectorLabel ?? detectorLabel(noiseSuppressionEnabled: noiseSuppressionEnabled),
            detectorSource: detector?.detectorSource ?? detectorSource(noiseSuppressionEnabled: noiseSuppressionEnabled),
            provenance: analysisProvenance
        )
    }

    static func shouldPublishProgress(
        processedDuration: TimeInterval,
        duration: TimeInterval,
        now: TimeInterval,
        state: inout WaveformProgressPublishState
    ) -> Bool {
        let progress = min(0.99, max(0.0, processedDuration / max(duration, 0.001)))
        return WaveformProgressPublishPolicy.shouldPublish(
            fraction: progress,
            now: now,
            state: &state
        )
    }

    private static func publishProgressIfNeeded(
        processedDuration: TimeInterval,
        duration: TimeInterval,
        progressPublishState: inout WaveformProgressPublishState,
        onProgress: (@Sendable (Double) -> Void)?
    ) {
        guard let onProgress else { return }
        let now = ProcessInfo.processInfo.systemUptime
        guard shouldPublishProgress(
            processedDuration: processedDuration,
            duration: duration,
            now: now,
            state: &progressPublishState
        ) else {
            return
        }
        onProgress(min(0.99, max(0.0, processedDuration / max(duration, 0.001))))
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
        sensitivitySettings: WaveformVADSensitivitySettings = OfflineVADTuning.defaults,
        fusionStrategy: AudioSpeechRegionFusionStrategy = .productionDefault
    ) -> [WaveformSpeechRange] {
        fusionStrategy.implementation.fuse(
            vadRanges: vadRanges,
            energyRanges: energyRanges,
            durationLimit: durationLimit,
            sensitivitySettings: sensitivitySettings.normalized
        )
    }

    static func detectEnergySpeechRanges(
        fromMonoPCMInt16 samples: [Int16],
        sampleRate: Int,
        sensitivitySettings: WaveformVADSensitivitySettings = OfflineVADTuning.defaults,
        fusionStrategy: AudioSpeechRegionFusionStrategy = .productionDefault
    ) -> [WaveformSpeechRange] {
        guard !samples.isEmpty, sampleRate > 0 else { return [] }
        let resolvedSettings = sensitivitySettings.normalized
        let frameSampleCount = max(1, (sampleRate * resolvedSettings.frameDurationMilliseconds) / 1_000)
        return detectEnergySpeechRanges(
            from: collectFrameAmplitudeSummary(samples, frameSampleCount: frameSampleCount),
            sampleRate: sampleRate,
            sensitivitySettings: resolvedSettings,
            fusionStrategy: fusionStrategy
        )
    }

    private static func detectEnergySpeechRanges(
        from summary: EnergyFrameAmplitudeSummary,
        sampleRate: Int,
        sensitivitySettings: WaveformVADSensitivitySettings = OfflineVADTuning.defaults,
        fusionStrategy: AudioSpeechRegionFusionStrategy = .productionDefault
    ) -> [WaveformSpeechRange] {
        guard !summary.amplitudes.isEmpty,
              summary.amplitudes.count == summary.zeroCrossingRates.count,
              summary.amplitudes.count == summary.frameSampleCounts.count,
              summary.totalSampleCount > 0,
              sampleRate > 0 else {
            return []
        }
        let resolvedSettings = sensitivitySettings.normalized
        let onsetThreshold = adaptiveEnergyThreshold(
            summary.amplitudes,
            sensitivitySettings: resolvedSettings
        )
        var gate = VoiceInputEnergyVADGate(
            threshold: onsetThreshold,
            releaseThreshold: onsetThreshold * fusionStrategy.energyReleaseThresholdFactor,
            minimumSpeechDuration: resolvedSettings.energyMinimumSpeechDuration,
            silenceHoldDuration: resolvedSettings.energySilenceHoldDuration,
            leadingPadding: resolvedSettings.energyLeadingPadding,
            trailingPadding: resolvedSettings.energyTrailingPadding,
            leadingSupportMaximumDuration: fusionStrategy.leadingZCRSupportMaximumDuration
        )
        var segments: [VoiceInputVADSegment] = []
        segments.reserveCapacity(summary.amplitudes.count)
        var processedSamples = 0

        for index in summary.amplitudes.indices {
            let amplitude = summary.amplitudes[index]
            let zeroCrossingRate = summary.zeroCrossingRates[index]
            let currentFrameCount = Int(summary.frameSampleCounts[index])
            let startTime = Double(processedSamples) / Double(sampleRate)
            let endTime = Double(processedSamples + currentFrameCount) / Double(sampleRate)
            if let segment = gate.consume(
                amplitude: amplitude,
                supportDetected: zeroCrossingRate >= fusionStrategy.zcrSupportMinimum
                    && zeroCrossingRate <= fusionStrategy.zcrSupportMaximum,
                bufferStartTime: startTime,
                bufferEndTime: endTime,
                detectorSource: "energy_gate"
            ) {
                segments.append(segment)
            }
            processedSamples += currentFrameCount
        }

        if let finalSegment = gate.finalize(
            at: Double(summary.totalSampleCount) / Double(sampleRate),
            detectorSource: "energy_gate"
        ) {
            segments.append(finalSegment)
        }

        return normalizeSpeechRanges(
            from: segments,
            durationLimit: Double(summary.totalSampleCount) / Double(sampleRate),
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

    private static func zeroCrossingRate(_ samples: ArraySlice<Int16>) -> Float {
        guard samples.count > 1 else { return 0 }
        var crossings = 0
        var previous = samples[samples.startIndex]
        for sample in samples.dropFirst() {
            if (previous < 0 && sample >= 0) || (previous >= 0 && sample < 0) {
                crossings += 1
            }
            previous = sample
        }
        return Float(crossings) / Float(samples.count - 1)
    }

    private static func collectFrameAmplitudeSummary(
        _ samples: [Int16],
        frameSampleCount: Int
    ) -> EnergyFrameAmplitudeSummary {
        guard !samples.isEmpty, frameSampleCount > 0 else {
            return EnergyFrameAmplitudeSummary(
                amplitudes: [],
                zeroCrossingRates: [],
                frameSampleCounts: [],
                totalSampleCount: 0
            )
        }
        var accumulator = EnergyFrameAmplitudeAccumulator(frameSampleCount: frameSampleCount)
        accumulator.append(samples)
        return accumulator.finalize()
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

    nonisolated static func intersectSpeechRanges(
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
        sensitivitySettings: WaveformVADSensitivitySettings,
        noiseSuppressionEnabled: Bool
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
                detectorLabel: detectorLabel(noiseSuppressionEnabled: noiseSuppressionEnabled),
                detectorSource: detectorSource(noiseSuppressionEnabled: noiseSuppressionEnabled),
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
