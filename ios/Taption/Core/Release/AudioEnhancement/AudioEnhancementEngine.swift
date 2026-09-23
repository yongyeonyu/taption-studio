import Foundation

nonisolated enum AudioEnhancementEngineID: String, Codable, Hashable, Sendable {
    case webRTCAudioProcessing = "webrtc-audio-processing"
    case taptionClearVoice = "taption-clear-voice"

    // NSF922L002 / ALL922P002: contiguous minimax groups from measured raw
    // speech/noise levels, including Clear Voice v4. Keep raw settings; UI edits pick a
    // representative. Weakest, default (5), and strongest settings are retained.
    var noiseReductionSteps: [(levels: ClosedRange<Int32>, representative: Int32)] {
        switch self {
        case .webRTCAudioProcessing:
            return [(1...1, 1), (2...3, 2), (4...6, 5), (7...8, 7), (9...10, 10)]
        case .taptionClearVoice:
            return [(1...1, 1), (2...3, 2), (4...6, 5), (7...10, 10)]
        }
    }

    func noiseReductionStep(for level: Int32) -> Int {
        guard level > 0 else { return 0 }
        return noiseReductionSteps.firstIndex { $0.levels.contains(level) }
            .map { $0 + 1 } ?? noiseReductionSteps.count
    }

    func noiseReductionLevel(forStep step: Int) -> Int32 {
        guard step > 0 else { return 0 }
        return noiseReductionSteps[min(step, noiseReductionSteps.count) - 1].representative
    }

    var version: String {
        switch self {
        case .webRTCAudioProcessing:
            return "v2.1@846fe90a289f58b7c9303a635142aa2c7caa93e5-phase-v2"
        case .taptionClearVoice:
            return "v4-spectral-smoothed-floor"
        }
    }
}

nonisolated enum AudioEnhancementOutputCodec: String, Codable, Hashable, Sendable {
    case alac
}

nonisolated enum AudioEnhancementOutputContainer: String, Codable, Hashable, Sendable {
    case m4a
}

nonisolated struct AudioEnhancementStageControls: Codable, Equatable, Hashable, Sendable {
    static let defaultLevel: Int32 = 5

    var enabled: Bool
    var noiseReductionLevel: Int32
    var speechEnhancementLevel: Int32

    init(
        enabled: Bool = false,
        noiseReductionLevel: Int32 = Self.defaultLevel,
        speechEnhancementLevel: Int32 = Self.defaultLevel
    ) {
        self.enabled = enabled
        self.noiseReductionLevel = noiseReductionLevel
        self.speechEnhancementLevel = speechEnhancementLevel
    }

    var isValid: Bool {
        Self.isValidLevel(noiseReductionLevel)
            && Self.isValidLevel(speechEnhancementLevel)
    }

    static func isValidLevel(_ level: Int32) -> Bool {
        (1...10).contains(level)
    }

    private enum CodingKeys: String, CodingKey {
        case enabled
        case noiseReductionLevel
        case speechEnhancementLevel
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try container.decodeIfPresent(Bool.self, forKey: .enabled) ?? false
        noiseReductionLevel = try container.decodeIfPresent(
            Int32.self,
            forKey: .noiseReductionLevel
        ) ?? Self.defaultLevel
        speechEnhancementLevel = try container.decodeIfPresent(
            Int32.self,
            forKey: .speechEnhancementLevel
        ) ?? Self.defaultLevel
        guard (0...10).contains(noiseReductionLevel) else {
            throw DecodingError.dataCorruptedError(
                forKey: .noiseReductionLevel,
                in: container,
                debugDescription: "Audio enhancement noise reduction must be between 0 and 10."
            )
        }
        guard Self.isValidLevel(speechEnhancementLevel) else {
            throw DecodingError.dataCorruptedError(
                forKey: .speechEnhancementLevel,
                in: container,
                debugDescription: "Audio enhancement level must be between 1 and 10."
            )
        }
    }
}

nonisolated struct AudioEnhancementPipelineStage: Equatable, Hashable, Sendable {
    let engine: AudioEnhancementEngineID
    let controls: AudioEnhancementStageControls
}

nonisolated struct AudioEnhancementPipelineSettings: Codable, Equatable, Hashable, Sendable {
    var webRTC: AudioEnhancementStageControls
    var clearVoice: AudioEnhancementStageControls

    init(
        webRTC: AudioEnhancementStageControls = .init(enabled: true),
        clearVoice: AudioEnhancementStageControls = .init()
    ) {
        self.webRTC = Self.normalizedWebRTC(webRTC)
        self.clearVoice = clearVoice
    }

    var isValid: Bool {
        (0...10).contains(webRTC.noiseReductionLevel)
            && AudioEnhancementStageControls.isValidLevel(webRTC.speechEnhancementLevel)
            && webRTC.enabled == isWebRTCNoiseReductionEnabled
            && clearVoice.isValid
    }

    var isRunnable: Bool {
        isValid && (isWebRTCNoiseReductionEnabled || clearVoice.enabled)
    }

    var isWebRTCNoiseReductionEnabled: Bool {
        webRTC.noiseReductionLevel > 0
    }

    var normalized: Self {
        Self(webRTC: webRTC, clearVoice: clearVoice)
    }

    /// The order is intentionally fixed and is part of the persisted settings
    /// contract. No user-defined or synthetic chain engine is introduced.
    var enabledStages: [AudioEnhancementPipelineStage] {
        [
            isWebRTCNoiseReductionEnabled
                ? AudioEnhancementPipelineStage(
                    engine: .webRTCAudioProcessing,
                    controls: webRTC
                )
                : nil,
            clearVoice.enabled
                ? AudioEnhancementPipelineStage(
                    engine: .taptionClearVoice,
                    controls: clearVoice
                )
                : nil
        ].compactMap { $0 }
    }

    /// Legacy metadata keeps one engine ID. For a pipeline this is the last
    /// actual engine, never a synthetic chain identifier.
    var effectiveEngine: AudioEnhancementEngineID {
        enabledStages.last?.engine ?? .webRTCAudioProcessing
    }

    private static func normalizedWebRTC(
        _ controls: AudioEnhancementStageControls
    ) -> AudioEnhancementStageControls {
        var normalized = controls
        normalized.enabled = controls.noiseReductionLevel > 0
        return normalized
    }

    private enum CodingKeys: String, CodingKey {
        case webRTC
        case clearVoice
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        var webRTC = try container.decodeIfPresent(
            AudioEnhancementStageControls.self,
            forKey: .webRTC
        ) ?? .init(enabled: true)
        // Before level 0 became the WebRTC Off state, the independent switch
        // could persist `enabled=false` while retaining its last 1...10 level.
        // Preserve that user choice when reading the older representation.
        if !webRTC.enabled, webRTC.noiseReductionLevel > 0 {
            webRTC.noiseReductionLevel = 0
        }
        self.init(
            webRTC: webRTC,
            clearVoice: try container.decodeIfPresent(
                AudioEnhancementStageControls.self,
                forKey: .clearVoice
            ) ?? .init()
        )
        guard isValid else {
            throw DecodingError.dataCorruptedError(
                forKey: .webRTC,
                in: container,
                debugDescription: "Audio enhancement pipeline settings are invalid."
            )
        }
    }
}

nonisolated struct AudioEnhancementSettings: Codable, Equatable, Hashable, Sendable {
    let engine: AudioEnhancementEngineID
    let noiseReductionLevel: Int32
    let speechEnhancementLevel: Int32
    let pipeline: AudioEnhancementPipelineSettings?

    /// Kept as the v1 compatibility spelling for callers and persisted
    /// manifests. New runs use the two independent controls above.
    var suppressionLevel: Int32 { noiseReductionLevel }

    private enum CodingKeys: String, CodingKey {
        case engine
        case suppressionLevel
        case noiseReductionLevel
        case speechEnhancementLevel
        case pipeline
    }

    init(
        engine: AudioEnhancementEngineID = .webRTCAudioProcessing,
        suppressionLevel: Int32 = WebRTCAPMNoiseSuppressor.defaultLevel.rawValue,
        noiseReductionLevel: Int32? = nil,
        speechEnhancementLevel: Int32? = nil
    ) {
        self.engine = engine
        self.noiseReductionLevel = noiseReductionLevel ?? suppressionLevel
        self.speechEnhancementLevel = speechEnhancementLevel ?? suppressionLevel
        self.pipeline = nil
    }

    init(pipeline: AudioEnhancementPipelineSettings) {
        let normalized = pipeline.normalized
        self.pipeline = normalized
        self.engine = normalized.effectiveEngine
        let controls = normalized.enabledStages.last?.controls
            ?? AudioEnhancementStageControls()
        self.noiseReductionLevel = controls.noiseReductionLevel
        self.speechEnhancementLevel = controls.speechEnhancementLevel
    }

    var isValid: Bool {
        if let pipeline {
            guard pipeline.isRunnable, let last = pipeline.enabledStages.last else { return false }
            return engine == last.engine
                && noiseReductionLevel == last.controls.noiseReductionLevel
                && speechEnhancementLevel == last.controls.speechEnhancementLevel
        }
        return (1...10).contains(noiseReductionLevel) && (1...10).contains(speechEnhancementLevel)
    }

    var processingVersion: String {
        guard let pipeline else { return engine.version }
        return "pipeline-v2/levels-v1/" + pipeline.enabledStages.map {
            "\($0.engine.rawValue)@\($0.engine.version)"
        }.joined(separator: "->")
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        engine = try container.decode(AudioEnhancementEngineID.self, forKey: .engine)
        let legacyLevel = try container.decodeIfPresent(Int32.self, forKey: .suppressionLevel)
            ?? WebRTCAPMNoiseSuppressor.defaultLevel.rawValue
        noiseReductionLevel = try container.decodeIfPresent(
            Int32.self,
            forKey: .noiseReductionLevel
        ) ?? legacyLevel
        speechEnhancementLevel = try container.decodeIfPresent(
            Int32.self,
            forKey: .speechEnhancementLevel
        ) ?? legacyLevel
        pipeline = try container.decodeIfPresent(
            AudioEnhancementPipelineSettings.self,
            forKey: .pipeline
        )
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(engine, forKey: .engine)
        try container.encode(noiseReductionLevel, forKey: .suppressionLevel)
        try container.encode(noiseReductionLevel, forKey: .noiseReductionLevel)
        try container.encode(speechEnhancementLevel, forKey: .speechEnhancementLevel)
        try container.encodeIfPresent(pipeline, forKey: .pipeline)
    }
}

nonisolated struct AudioEnhancementPCM: Equatable, Sendable {
    let sampleRate: Int
    let channelCount: Int
    let interleavedSamples: [Int16]

    var frameCount: Int {
        guard channelCount > 0 else { return 0 }
        return interleavedSamples.count / channelCount
    }
}

nonisolated struct AudioEnhancementChannelLayout: Codable, Equatable, Hashable, Sendable {
    let channelCount: Int
    let layoutTag: UInt32
    let channelBitmap: UInt32
    let orderedChannelLabels: [UInt32]

    enum CodingKeys: String, CodingKey {
        case channelCount = "channel_count"
        case layoutTag = "layout_tag"
        case channelBitmap = "channel_bitmap"
        case orderedChannelLabels = "ordered_channel_labels"
    }
}

nonisolated struct AudioEnhancementSourceSnapshot: Sendable {
    let mediaURL: URL
    let mediaIdentity: String
    let audioTrackIdentity: String
    let projectRevision: UInt64
    let originalMediaSHA256: String
    let channelLayout: AudioEnhancementChannelLayout
    let pcm: AudioEnhancementPCM
}

nonisolated enum AudioEnhancementInputAdmission {
    static let supportedSampleRates: Set<Int> = [16_000, 32_000, 48_000]
    static let supportedChannelCounts = 1...8

    static func validate(_ pcm: AudioEnhancementPCM) throws {
        guard supportedSampleRates.contains(pcm.sampleRate) else {
            throw AudioEnhancementError.unsupportedSampleRate(pcm.sampleRate)
        }
        guard supportedChannelCounts.contains(pcm.channelCount) else {
            throw AudioEnhancementError.unsupportedChannelCount(pcm.channelCount)
        }
        guard !pcm.interleavedSamples.isEmpty else {
            throw AudioEnhancementError.emptyInput
        }
        guard pcm.interleavedSamples.count.isMultiple(of: pcm.channelCount) else {
            throw AudioEnhancementError.invalidSampleCount
        }
    }
}

nonisolated enum AudioEnhancementError: Error, Equatable {
    case unsupportedSampleRate(Int)
    case unsupportedChannelCount(Int)
    case emptyInput
    case invalidSampleCount
    case invalidChannelLayout
    case invalidSuppressionLevel(Int32)
    case invalidPipelineSettings
    case cancelled
    case staleGeneration
    case destinationIsOriginal
    case destinationAlreadyExists
    case sourceMediaMissing
    case sourceReadFailed
    case sourceChangedDuringRun
    case outputDirectoryUnavailable
    case outputWriteFailed
    case outputReadbackFailed
    case outputFormatMismatch
    case outputSampleCountMismatch(expected: Int, actual: Int)
    case outputSamplesMismatch(index: Int)
    case outputChecksumFailed
}

nonisolated struct AudioEnhancementProgress: Equatable, Sendable {
    let processedFrameCount: Int
    let totalFrameCount: Int
    let fractionComplete: Double
}

nonisolated struct AudioEnhancementSignalMetrics: Codable, Equatable, Sendable {
    let sampleCount: Int
    let durationSeconds: Double
    let rms: Double
    let peak: Double
    let clippedSampleCount: Int

    static func measure(
        samples: [Int16],
        sampleRate: Int,
        channelCount: Int = 1
    ) -> Self {
        guard !samples.isEmpty, sampleRate > 0, channelCount > 0 else {
            return Self(
                sampleCount: samples.count,
                durationSeconds: 0,
                rms: 0,
                peak: 0,
                clippedSampleCount: 0
            )
        }

        var sumSquares = 0.0
        var peak = 0.0
        var clippedSampleCount = 0
        for sample in samples {
            let normalized = Double(sample) / 32_768.0
            sumSquares += normalized * normalized
            peak = max(peak, abs(normalized))
            if sample == Int16.min || sample == Int16.max {
                clippedSampleCount += 1
            }
        }
        return Self(
            sampleCount: samples.count,
            durationSeconds: Double(samples.count / channelCount) / Double(sampleRate),
            rms: sqrt(sumSquares / Double(samples.count)),
            peak: peak,
            clippedSampleCount: clippedSampleCount
        )
    }
}

nonisolated final class AudioEnhancementRunCoordinator: @unchecked Sendable {
    private let lock = NSLock()
    private var latestGeneration: UInt64 = 0
    private var cancelledGenerations: Set<UInt64> = []

    func begin() -> AudioEnhancementRunToken {
        lock.lock()
        defer { lock.unlock() }
        latestGeneration &+= 1
        return AudioEnhancementRunToken(generation: latestGeneration, coordinator: self)
    }

    func cancel(_ token: AudioEnhancementRunToken) {
        lock.lock()
        defer { lock.unlock() }
        guard token.coordinatorIdentity == ObjectIdentifier(self) else { return }
        cancelledGenerations.insert(token.generation)
    }

    fileprivate func check(generation: UInt64) throws {
        lock.lock()
        defer { lock.unlock() }
        if cancelledGenerations.contains(generation) {
            throw AudioEnhancementError.cancelled
        }
        guard generation == latestGeneration else {
            throw AudioEnhancementError.staleGeneration
        }
    }

    fileprivate func publish(
        generation: UInt64,
        operation: () throws -> Void
    ) throws {
        lock.lock()
        defer { lock.unlock() }
        if cancelledGenerations.contains(generation) {
            throw AudioEnhancementError.cancelled
        }
        guard generation == latestGeneration else {
            throw AudioEnhancementError.staleGeneration
        }
        try operation()
    }
}

nonisolated final class AudioEnhancementRunToken: @unchecked Sendable {
    let generation: UInt64
    fileprivate let coordinatorIdentity: ObjectIdentifier
    private let coordinator: AudioEnhancementRunCoordinator

    fileprivate init(generation: UInt64, coordinator: AudioEnhancementRunCoordinator) {
        self.generation = generation
        self.coordinatorIdentity = ObjectIdentifier(coordinator)
        self.coordinator = coordinator
    }

    func cancel() {
        coordinator.cancel(self)
    }

    func check() throws {
        try coordinator.check(generation: generation)
    }

    func publish(operation: () throws -> Void) throws {
        try coordinator.publish(generation: generation, operation: operation)
    }
}

nonisolated struct AudioEnhancementEngineResult: Sendable {
    let engine: AudioEnhancementEngineID
    let inputSamples: [Int16]
    let samples: [Int16]
    let inputMetrics: AudioEnhancementSignalMetrics
    let outputMetrics: AudioEnhancementSignalMetrics
    let processedFrameCount: Int
    let algorithmicDelayFrames: Int
    let processingElapsedMilliseconds: Double

    var changedSampleCount: Int {
        zip(inputSamples, samples).reduce(into: 0) { count, pair in
            if pair.0 != pair.1 { count += 1 }
        }
    }
}

/// A first-party, model-free voice cleanup pass. It operates in bounded 10 ms
/// frames, tracks a slowly changing noise floor, removes DC drift and applies
/// a soft limiter. It is deliberately deterministic and does not downmix,
/// resample, pad or otherwise change the source frame/channel truth.
nonisolated struct TaptionClearVoiceAudioEnhancementEngine {
    static let engineID = AudioEnhancementEngineID.taptionClearVoice

    func process(
        _ source: AudioEnhancementPCM,
        settings: AudioEnhancementSettings = .init(engine: .taptionClearVoice),
        controls: AudioEnhancementStageControls? = nil,
        run: AudioEnhancementRunToken,
        onProgress: (@Sendable (AudioEnhancementProgress) -> Void)? = nil
    ) throws -> AudioEnhancementEngineResult {
        try AudioEnhancementInputAdmission.validate(source)
        guard settings.engine == Self.engineID else {
            throw AudioEnhancementError.invalidSuppressionLevel(settings.noiseReductionLevel)
        }
        guard (1...10).contains(Int(settings.noiseReductionLevel)),
              (1...10).contains(Int(settings.speechEnhancementLevel)),
              controls?.isValid != false else {
            throw AudioEnhancementError.invalidSuppressionLevel(settings.noiseReductionLevel)
        }

        try run.check()
        let start = DispatchTime.now().uptimeNanoseconds
        let inputSamples = source.interleavedSamples
        let channelCount = source.channelCount
        let frameCount = source.frameCount
        let frameSize = source.sampleRate / 100
        let totalFrameCount = (frameCount + frameSize - 1) / frameSize
        // 1-10 controls map linearly to a 0...1 strength. The legacy `controls:
        // nil` callers reuse the same mapping instead of a 0..3 array index, so
        // no code path can crash on a widened level.
        let noiseReductionLevel = controls?.noiseReductionLevel ?? settings.noiseReductionLevel
        let speechEnhancementLevel = controls?.speechEnhancementLevel ?? settings.speechEnhancementLevel
        let noiseStrength = Double(noiseReductionLevel - 1) / 9
        let speechGain = 1 + 0.12 * Double(speechEnhancementLevel - 1) / 9

        // Spectral sub-band gating is the primary path (deterministic overlap-add
        // STFT). It replaces musical noise better than a single broadband gate
        // and judges the gate on the 300-3400 Hz speech band. The time-domain
        // gate below remains as a bounded fallback when the frame size is too
        // small for a stable transform.
        if let spectral = try TaptionClearVoiceSpectralGate.process(
            source,
            noiseStrength: noiseStrength,
            speechGain: speechGain,
            run: run,
            onProgress: onProgress
        ) {
            let elapsed = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000.0
            return AudioEnhancementEngineResult(
                engine: Self.engineID,
                inputSamples: inputSamples,
                samples: spectral,
                inputMetrics: .measure(
                    samples: inputSamples,
                    sampleRate: source.sampleRate,
                    channelCount: channelCount
                ),
                outputMetrics: .measure(
                    samples: spectral,
                    sampleRate: source.sampleRate,
                    channelCount: channelCount
                ),
                processedFrameCount: totalFrameCount,
                algorithmicDelayFrames: 0,
                processingElapsedMilliseconds: elapsed
            )
        }

        var outputSamples = inputSamples
        var previousInput = Array(repeating: 0.0, count: channelCount)
        var previousOutput = Array(repeating: 0.0, count: channelCount)
        var noiseFloor = Array(repeating: 0.008, count: channelCount)
        let attenuation = 0.62 - 0.46 * noiseStrength

        for frameStart in stride(from: 0, to: frameCount, by: frameSize) {
            try run.check()
            let frameEnd = min(frameCount, frameStart + frameSize)
            for channel in 0..<channelCount {
                var energy = 0.0
                for frame in frameStart..<frameEnd {
                    let sample = Double(inputSamples[frame * channelCount + channel]) / 32_768.0
                    energy += sample * sample
                }
                let frameLength = max(1, frameEnd - frameStart)
                let rms = sqrt(energy / Double(frameLength))
                if rms < noiseFloor[channel] * 2.5 {
                    noiseFloor[channel] = min(
                        0.25,
                        noiseFloor[channel] * 0.98 + rms * 0.02
                    )
                } else {
                    noiseFloor[channel] = max(
                        0.0005,
                        noiseFloor[channel] * 0.999
                    )
                }
                let gate = noiseFloor[channel] * (1.3 + noiseStrength * 3 * 0.15)
                for frame in frameStart..<frameEnd {
                    let index = frame * channelCount + channel
                    let input = Double(inputSamples[index]) / 32_768.0
                    let highPassed = input - previousInput[channel] + 0.995 * previousOutput[channel]
                    previousInput[channel] = input
                    let distanceFromFloor = abs(highPassed)
                    let gain = distanceFromFloor < gate ? attenuation : 1.0
                    let limited = max(-0.98, min(0.98, highPassed * gain * speechGain))
                    previousOutput[channel] = limited
                    outputSamples[index] = Int16((limited * 32_767.0).rounded())
                }
            }
            let completed = min(totalFrameCount, (frameEnd + frameSize - 1) / frameSize)
            onProgress?(AudioEnhancementProgress(
                processedFrameCount: completed,
                totalFrameCount: totalFrameCount,
                fractionComplete: min(1, Double(frameEnd) / Double(frameCount))
            ))
            try run.check()
        }

        onProgress?(AudioEnhancementProgress(
            processedFrameCount: totalFrameCount,
            totalFrameCount: totalFrameCount,
            fractionComplete: 1
        ))
        let elapsed = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000.0
        return AudioEnhancementEngineResult(
            engine: Self.engineID,
            inputSamples: inputSamples,
            samples: outputSamples,
            inputMetrics: AudioEnhancementSignalMetrics.measure(
                samples: inputSamples,
                sampleRate: source.sampleRate,
                channelCount: channelCount
            ),
            outputMetrics: AudioEnhancementSignalMetrics.measure(
                samples: outputSamples,
                sampleRate: source.sampleRate,
                channelCount: channelCount
            ),
            processedFrameCount: totalFrameCount,
            algorithmicDelayFrames: 0,
            processingElapsedMilliseconds: elapsed
        )
    }
}

nonisolated enum AudioEnhancementProcessingEngine {
    static func process(
        _ source: AudioEnhancementPCM,
        settings: AudioEnhancementSettings,
        run: AudioEnhancementRunToken,
        onProgress: (@Sendable (AudioEnhancementProgress) -> Void)? = nil
    ) throws -> AudioEnhancementEngineResult {
        if let pipeline = settings.pipeline {
            guard settings.isValid else { throw AudioEnhancementError.invalidPipelineSettings }
            let stages = pipeline.enabledStages
            try AudioEnhancementInputAdmission.validate(source)
            let start = DispatchTime.now().uptimeNanoseconds
            let frameCount = (source.frameCount + source.sampleRate / 100 - 1) / (source.sampleRate / 100)
            var pcm = source
            var delay = 0
            for (index, stage) in stages.enumerated() {
                try run.check()
                let progress: @Sendable (AudioEnhancementProgress) -> Void = { value in
                    onProgress?(AudioEnhancementProgress(
                        processedFrameCount: index * frameCount + value.processedFrameCount,
                        totalFrameCount: stages.count * frameCount,
                        fractionComplete: (Double(index) + value.fractionComplete) / Double(stages.count)
                    ))
                }
                let stageSettings = AudioEnhancementSettings(engine: stage.engine, suppressionLevel: 3)
                let result: AudioEnhancementEngineResult
                switch stage.engine {
                case .webRTCAudioProcessing:
                    result = try WebRTCAudioEnhancementEngine().process(
                        pcm, settings: stageSettings, controls: stage.controls, run: run, onProgress: progress
                    )
                case .taptionClearVoice:
                    result = try TaptionClearVoiceAudioEnhancementEngine().process(
                        pcm, settings: stageSettings, controls: stage.controls, run: run, onProgress: progress
                    )
                }
                delay += result.algorithmicDelayFrames
                pcm = AudioEnhancementPCM(sampleRate: source.sampleRate, channelCount: source.channelCount,
                                          interleavedSamples: result.samples)
            }
            try run.check()
            return AudioEnhancementEngineResult(
                engine: settings.engine, inputSamples: source.interleavedSamples, samples: pcm.interleavedSamples,
                inputMetrics: .measure(samples: source.interleavedSamples, sampleRate: source.sampleRate, channelCount: source.channelCount),
                outputMetrics: .measure(samples: pcm.interleavedSamples, sampleRate: source.sampleRate, channelCount: source.channelCount),
                processedFrameCount: frameCount * stages.count, algorithmicDelayFrames: delay,
                processingElapsedMilliseconds: Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
            )
        }
        switch settings.engine {
        case .webRTCAudioProcessing:
            return try WebRTCAudioEnhancementEngine().process(
                source,
                settings: settings,
                run: run,
                onProgress: onProgress
            )
        case .taptionClearVoice:
            return try TaptionClearVoiceAudioEnhancementEngine().process(
                source,
                settings: settings,
                run: run,
                onProgress: onProgress
            )
        }
    }
}

nonisolated struct WebRTCAudioEnhancementEngine {
    // Native impulse peaks for the pinned APM binary. Compensate before dry/wet
    // mixing; the 32 kHz QMF still has frequency-dependent phase response.
    static func latencySamples(at sampleRate: Int) -> Int {
        switch sampleRate {
        case 16_000: return 96
        case 32_000: return 196
        case 48_000: return 334
        default: return 0 // Input admission rejects unsupported rates.
        }
    }

    static let engineID = AudioEnhancementEngineID.webRTCAudioProcessing

    /// The phase-preserving reconstruction is less destructive than the raw
    /// APM waveform. Preserve the measured 0.7 default at level 5, then taper
    /// the remaining levels to a fully wet level 10 without collapsing levels.
    static func phaseWetMix(noiseReductionLevel: Int32) -> Double {
        if noiseReductionLevel <= 5 {
            return Double(noiseReductionLevel) / 10 + 0.2
        }
        return 0.7 + 0.06 * Double(noiseReductionLevel - 5)
    }

    func process(
        _ source: AudioEnhancementPCM,
        settings: AudioEnhancementSettings = .init(),
        controls: AudioEnhancementStageControls? = nil,
        run: AudioEnhancementRunToken,
        onProgress: (@Sendable (AudioEnhancementProgress) -> Void)? = nil
    ) throws -> AudioEnhancementEngineResult {
        try AudioEnhancementInputAdmission.validate(source)
        guard settings.engine == Self.engineID else {
            throw AudioEnhancementError.invalidSuppressionLevel(settings.noiseReductionLevel)
        }
        // The native APM exposes four suppression modes. A 1-10 level maps onto
        // those four modes for mode selection; phaseWetMix preserves the
        // measured blend offset while keeping the same level ordering.
        guard (1...10).contains(Int(settings.noiseReductionLevel)),
              (1...10).contains(Int(settings.speechEnhancementLevel)),
              controls?.isValid != false else {
            throw AudioEnhancementError.invalidSuppressionLevel(settings.noiseReductionLevel)
        }
        let level = WebRTCAPMNoiseSuppressor.Level(
            rawValue: Int32(min(3, max(0, (Int(controls?.noiseReductionLevel ?? settings.noiseReductionLevel) - 1) * 4 / 10)))
        ) ?? WebRTCAPMNoiseSuppressor.defaultLevel

        try run.check()
        let start = DispatchTime.now().uptimeNanoseconds
        let totalFrameCount = source.frameCount
        let frameSize = source.sampleRate / 100
        let apmFrameCount = (totalFrameCount + frameSize - 1) / frameSize
        let inputSamples = source.interleavedSamples
        let channelCount = source.channelCount
        var suppressors = try (0..<channelCount).map { _ in
            try WebRTCAPMNoiseSuppressor(
                sampleRate: source.sampleRate,
                level: level
            )
        }
        let wetMix = Self.phaseWetMix(
            noiseReductionLevel: controls?.noiseReductionLevel ?? settings.noiseReductionLevel
        )
        let speechGain = 1 + 0.12 * Double((controls?.speechEnhancementLevel ?? settings.speechEnhancementLevel) - 1) / 9
        let latency = Self.latencySamples(at: source.sampleRate)
        var alignedWetSamples = [Int16](repeating: 0, count: inputSamples.count)
        for frameStart in stride(from: 0, to: totalFrameCount + latency, by: frameSize) {
            try run.check()
            let inputEnd = min(totalFrameCount, frameStart + frameSize)
            let outputStart = max(0, frameStart - latency)
            let outputEnd = min(totalFrameCount, frameStart + frameSize - latency)
            for channel in 0..<channelCount {
                var channelSamples = [Int16](repeating: 0, count: frameSize)
                if frameStart < inputEnd {
                    for frame in frameStart..<inputEnd {
                        channelSamples[frame - frameStart] = inputSamples[frame * channelCount + channel]
                    }
                }
                let filtered = try suppressors[channel].append(channelSamples)
                guard filtered.count == frameSize else {
                    throw AudioEnhancementError.outputSampleCountMismatch(expected: frameSize, actual: filtered.count)
                }
                for frame in outputStart..<outputEnd {
                    let index = frame * channelCount + channel
                    let wetIndex = frame + latency - frameStart
                    alignedWetSamples[index] = filtered[wetIndex]
                }
            }
            let completed = (outputEnd + frameSize - 1) / frameSize
            if completed.isMultiple(of: max(1, apmFrameCount / 100)) || outputEnd == totalFrameCount {
                onProgress?(AudioEnhancementProgress(
                    processedFrameCount: completed,
                    totalFrameCount: apmFrameCount,
                    fractionComplete: 0.5 * Double(outputEnd) / Double(totalFrameCount)
                ))
            }
            try run.check()
        }
        var outputSamples = [Int16](repeating: 0, count: inputSamples.count)
        try WebRTCPhasePreservingPostprocessor.processFrames(
            sampleRate: source.sampleRate,
            channelCount: channelCount,
            frameCount: totalFrameCount,
            wetMix: wetMix,
            speechGain: speechGain,
            run: run,
            readDryChannel: { range, channel in
                range.map { inputSamples[$0 * channelCount + channel] }
            },
            readWetChannel: { range, channel in
                range.map { alignedWetSamples[$0 * channelCount + channel] }
            },
            writeChannel: { start, channel, samples in
                for (offset, sample) in samples.enumerated() {
                    outputSamples[(start + offset) * channelCount + channel] = sample
                }
            },
            onProgress: { progress in
                onProgress?(AudioEnhancementProgress(
                    processedFrameCount: Int((progress.fractionComplete * Double(apmFrameCount)).rounded()),
                    totalFrameCount: apmFrameCount,
                    fractionComplete: 0.5 + 0.5 * progress.fractionComplete
                ))
            }
        )

        let elapsed = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000.0
        let inputMetrics = AudioEnhancementSignalMetrics.measure(
            samples: inputSamples,
            sampleRate: source.sampleRate,
            channelCount: channelCount
        )
        let outputMetrics = AudioEnhancementSignalMetrics.measure(
            samples: outputSamples,
            sampleRate: source.sampleRate,
            channelCount: channelCount
        )
        return AudioEnhancementEngineResult(
            engine: Self.engineID,
            inputSamples: inputSamples,
            samples: outputSamples,
            inputMetrics: inputMetrics,
            outputMetrics: outputMetrics,
            processedFrameCount: apmFrameCount,
            algorithmicDelayFrames: 0,
            processingElapsedMilliseconds: elapsed
        )
    }
}
