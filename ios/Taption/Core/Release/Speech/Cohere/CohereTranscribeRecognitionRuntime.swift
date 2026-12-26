@preconcurrency import AVFoundation
import CoreML
import FluidAudio
import Foundation

// CTR1208A03: the Cohere engine's run. The app owns the windowing: it decodes
// one speech section at a time, so every subtitle time is an edge the app's
// own speech detection produced. The engine supplies text only.

/// Text of one model window (at most 35 s of audio).
nonisolated struct CohereTranscribeWindowResult: Equatable, Sendable {
    let text: String
    /// The decode ran out of token budget before the end of the window, so
    /// the tail of the window's speech may be missing.
    let reachedTokenLimit: Bool
}

/// The model call, separated from the SDK so the run is tested with a
/// stand-in. `antiLoop` asks for the repetition penalty the 2.0 checkpoints
/// do not apply by default.
nonisolated protocol CohereTranscribeWindowDecoding: Sendable {
    func decode(
        samples: [Float],
        languageCode: String?,
        antiLoop: Bool
    ) async throws -> CohereTranscribeWindowResult
}

/// 16 kHz mono samples of the extracted audio, read a range at a time.
nonisolated protocol CohereTranscribeAudioReading: Sendable {
    func samples(in range: RecognitionTimeRange) throws -> [Float]
}

nonisolated enum CohereTranscribeRecognitionError: Error, Equatable, Sendable {
    case modelNotInstalled
    case modelVerificationFailed
    case deviceNotSupported
    /// No speech sections to decode against: without them a subtitle time
    /// would have to be invented.
    case speechSectionsUnavailable
    case unsupportedAudioFormat
    case modelLoadFailed
    case decodeFailed

    /// Closed token for logs. Never carries subtitle text.
    var logToken: String {
        switch self {
        case .modelNotInstalled: return "model_not_installed"
        case .modelVerificationFailed: return "model_verification_failed"
        case .deviceNotSupported: return "device_not_supported"
        case .speechSectionsUnavailable: return "speech_sections_unavailable"
        case .unsupportedAudioFormat: return "unsupported_audio_format"
        case .modelLoadFailed: return "model_load_failed"
        case .decodeFailed: return "decode_failed"
        }
    }

    /// English source of the one-line notice; the UI localizes it.
    var userMessage: String {
        switch self {
        case .modelNotInstalled, .modelVerificationFailed:
            return AppUIStrings.cohereFallbackModelMissing
        case .deviceNotSupported:
            return AppUIStrings.cohereFallbackDeviceNotSupported
        case .speechSectionsUnavailable:
            return AppUIStrings.cohereFallbackNoSpeechSections
        case .unsupportedAudioFormat, .modelLoadFailed, .decodeFailed:
            return AppUIStrings.cohereFallbackRunFailed
        }
    }
}

/// What to do after a Cohere run did not produce subtitles: the same rule as
/// the cloud engine. A failure never ends without subtitles being attempted
/// on the default engine.
nonisolated enum CohereTranscribeFallbackPolicy {
    enum Decision: Equatable, Sendable {
        case runDefaultEngine(notice: String, reason: String)
        /// The user stopped the run: no fallback, no notice.
        case stop
    }

    static func decision(for error: Error) -> Decision {
        if error is CancellationError { return .stop }
        let mapped = (error as? CohereTranscribeRecognitionError) ?? .decodeFailed
        return .runDefaultEngine(notice: mapped.userMessage, reason: mapped.logToken)
    }
}

/// Counts for the automation log. No subtitle text.
nonisolated struct CohereTranscribeRunDiagnostics: Equatable, Sendable {
    var unitCount = 0
    var longUnitCount = 0
    var windowCount = 0
    var silentWindowCount = 0
    var droppedShortRangeCount = 0
    var emptyUnitCount = 0
    /// Subtitle edges placed inside a unit by character share.
    var estimatedEdgeCount = 0
    var collapsedRepeatCount = 0
    /// Windows decoded again with the anti-loop settings.
    var retriedWindowCount = 0
    /// Windows cut in two at their quietest point and decoded again.
    var splitWindowCount = 0
    /// Windows that still ran out of token budget after every retry.
    var tokenLimitWindowCount = 0
    var unmatchedSeamCount = 0

    var automationFields: [String: AutomationLogValue] {
        [
            "cohere_unit_count": .int(unitCount),
            "cohere_long_unit_count": .int(longUnitCount),
            "cohere_window_count": .int(windowCount),
            "cohere_silent_window_count": .int(silentWindowCount),
            "cohere_dropped_short_range_count": .int(droppedShortRangeCount),
            "cohere_empty_unit_count": .int(emptyUnitCount),
            "cohere_estimated_edge_count": .int(estimatedEdgeCount),
            "cohere_collapsed_repeat_count": .int(collapsedRepeatCount),
            "cohere_retried_window_count": .int(retriedWindowCount),
            "cohere_split_window_count": .int(splitWindowCount),
            "cohere_token_limit_window_count": .int(tokenLimitWindowCount),
            "cohere_unmatched_seam_count": .int(unmatchedSeamCount),
            "word_timestamps_supported": .bool(false)
        ]
    }
}

nonisolated struct CohereTranscribeRecognitionOutput: Equatable, Sendable {
    let chunks: [CohereTranscribeChunk]
    let diagnostics: CohereTranscribeRunDiagnostics
}

nonisolated enum CohereTranscribeRecognitionRuntime {
    static let sampleRate = 16_000
    /// Audio handed to the model is padded by this much on each side so a
    /// word at a section edge is not clipped. Subtitle times stay the
    /// section's own edges.
    static let edgePaddingSeconds: TimeInterval = 0.12
    /// -60 dBFS: a window quieter than this never reaches the model.
    static let silencePeak: Float = 0.001
    /// A window shorter than this is not cut in two.
    static let minimumSplitWindowSeconds: TimeInterval = 12

    static func transcribe(
        audio: any CohereTranscribeAudioReading,
        speechRanges: [RecognitionTimeRange],
        duration: TimeInterval,
        languageCode: String?,
        decoder: any CohereTranscribeWindowDecoding,
        cutBoundaryTimes: [TimeInterval] = [],
        onProgress: (@Sendable (Double) -> Void)? = nil
    ) async throws -> CohereTranscribeRecognitionOutput {
        let cutSplitRanges = Self.splittingSpeechRanges(
            speechRanges,
            atCutBoundaries: cutBoundaryTimes,
            duration: duration
        )
        let plan = CohereTranscribeDecodePlanner.plan(speechRanges: cutSplitRanges, duration: duration)
        var diagnostics = CohereTranscribeRunDiagnostics()
        diagnostics.unitCount = plan.units.count
        diagnostics.droppedShortRangeCount = plan.droppedShortRangeCount

        let totalSpeech = max(0.001, plan.units.reduce(0) { $0 + $1.range.duration })
        var finishedSpeech: TimeInterval = 0
        var chunks: [CohereTranscribeChunk] = []

        for unit in plan.units {
            try Task.checkCancellation()
            let windows = CohereTranscribeDecodePlanner.windows(for: unit)
            if unit.isLong { diagnostics.longUnitCount += 1 }

            var windowPieces: [[(range: RecognitionTimeRange, text: String)]] = []
            for window in windows {
                try Task.checkCancellation()
                diagnostics.windowCount += 1
                windowPieces.append(try await decodeWindow(
                    window,
                    audio: audio,
                    duration: duration,
                    languageCode: languageCode,
                    decoder: decoder,
                    diagnostics: &diagnostics
                ))
            }

            let unitChunks: [CohereTranscribeChunk]
            if windows.count == 1 {
                unitChunks = windowPieces[0].flatMap {
                    CohereTranscribeChunkMapper.chunks(text: $0.text, range: $0.range)
                }
            } else {
                // Overlapping windows: join their texts at the shared run, then
                // give each window's kept text the span it owns.
                let stitched = CohereTranscribeTextStitcher.stitch(
                    windowPieces.map { pieces in
                        let texts = pieces.map(\.text).filter { !$0.isEmpty }
                        let spaceless = CohereTranscribeTextTokens.isSpaceless(texts.joined())
                        return texts.joined(separator: spaceless ? "" : " ")
                    }
                )
                diagnostics.unmatchedSeamCount += stitched.unmatchedSeamCount
                let owned = CohereTranscribeDecodePlanner.ownedRanges(for: windows, in: unit)
                unitChunks = zip(stitched.pieces, owned).flatMap { text, range in
                    CohereTranscribeChunkMapper.chunks(text: text, range: range)
                }.enumerated().map { index, chunk in
                    // A seam between windows is an estimate too.
                    CohereTranscribeChunk(
                        startTime: chunk.startTime, endTime: chunk.endTime, text: chunk.text,
                        startIsEstimated: chunk.startIsEstimated || chunk.startTime > unit.range.start,
                        endIsEstimated: chunk.endIsEstimated || chunk.endTime < unit.range.end
                    )
                }
            }
            if unitChunks.isEmpty { diagnostics.emptyUnitCount += 1 }
            diagnostics.estimatedEdgeCount += unitChunks.reduce(0) {
                $0 + ($1.startIsEstimated ? 1 : 0) + ($1.endIsEstimated ? 1 : 0)
            }
            chunks.append(contentsOf: unitChunks)

            finishedSpeech += unit.range.duration
            onProgress?(min(1, finishedSpeech / totalSpeech))
        }
        onProgress?(1)
        return CohereTranscribeRecognitionOutput(chunks: chunks, diagnostics: diagnostics)
    }

    /// One window, with the loop and token-limit checks. Returns one piece,
    /// or two when the window had to be cut at its quietest point.
    private static func decodeWindow(
        _ window: RecognitionTimeRange,
        audio: any CohereTranscribeAudioReading,
        duration: TimeInterval,
        languageCode: String?,
        decoder: any CohereTranscribeWindowDecoding,
        diagnostics: inout CohereTranscribeRunDiagnostics
    ) async throws -> [(range: RecognitionTimeRange, text: String)] {
        let padded = paddedRange(window, duration: duration)
        let samples = try audio.samples(in: padded)
        guard !isEffectivelySilent(samples) else {
            diagnostics.silentWindowCount += 1
            return [(window, "")]
        }

        var result = try await decoder.decode(
            samples: samples, languageCode: languageCode, antiLoop: false
        )
        var checked = CohereTranscribeRepetitionGuard.collapse(result.text)
        if result.reachedTokenLimit || checked.isDegenerate {
            diagnostics.retriedWindowCount += 1
            try Task.checkCancellation()
            result = try await decoder.decode(
                samples: samples, languageCode: languageCode, antiLoop: true
            )
            checked = CohereTranscribeRepetitionGuard.collapse(result.text)
        }
        guard result.reachedTokenLimit else {
            diagnostics.collapsedRepeatCount += checked.collapsedRepeatCount
            return [(window, checked.text)]
        }

        // Still out of budget: the window holds more speech than one decode
        // can carry. Cut it at its quietest point and decode the halves.
        guard window.duration >= minimumSplitWindowSeconds,
              let splitOffset = quietestSplitOffset(in: samples) else {
            diagnostics.tokenLimitWindowCount += 1
            diagnostics.collapsedRepeatCount += checked.collapsedRepeatCount
            return [(window, checked.text)]
        }
        diagnostics.splitWindowCount += 1
        let splitTime = min(
            window.end,
            max(window.start, padded.start + Double(splitOffset) / Double(sampleRate))
        )
        var pieces: [(range: RecognitionTimeRange, text: String)] = []
        let halves: [(RecognitionTimeRange, ArraySlice<Float>)] = [
            (RecognitionTimeRange(start: window.start, end: splitTime), samples[..<splitOffset]),
            (RecognitionTimeRange(start: splitTime, end: window.end), samples[splitOffset...])
        ]
        for (range, slice) in halves {
            try Task.checkCancellation()
            guard range.end > range.start, !slice.isEmpty,
                  !isEffectivelySilent(Array(slice)) else { continue }
            let half = try await decoder.decode(
                samples: Array(slice), languageCode: languageCode, antiLoop: true
            )
            let halfChecked = CohereTranscribeRepetitionGuard.collapse(half.text)
            if half.reachedTokenLimit { diagnostics.tokenLimitWindowCount += 1 }
            diagnostics.collapsedRepeatCount += halfChecked.collapsedRepeatCount
            pieces.append((range, halfChecked.text))
        }
        return pieces
    }

    static func paddedRange(_ range: RecognitionTimeRange, duration: TimeInterval) -> RecognitionTimeRange {
        let room = max(0, CohereTranscribeDecodePlanner.maximumWindowSeconds - range.duration) / 2
        let padding = min(edgePaddingSeconds, room)
        return RecognitionTimeRange(
            start: max(0, range.start - padding),
            end: min(max(duration, range.end), range.end + padding)
        )
    }

    static func isEffectivelySilent(_ samples: [Float]) -> Bool {
        !samples.contains { abs($0) >= silencePeak }
    }

    /// Sample offset of the quietest 100 ms in the middle third, or nil when
    /// the audio is too short to cut.
    static func quietestSplitOffset(in samples: [Float]) -> Int? {
        let frame = sampleRate / 10
        let lower = samples.count / 3
        let upper = samples.count * 2 / 3
        guard upper - lower >= frame * 2 else { return nil }
        var bestOffset: Int?
        var bestEnergy = Float.greatestFiniteMagnitude
        var offset = lower
        while offset + frame <= upper {
            var energy: Float = 0
            for index in offset ..< offset + frame {
                energy += samples[index] * samples[index]
            }
            if energy < bestEnergy {
                bestEnergy = energy
                bestOffset = offset + frame / 2
            }
            offset += frame / 2
        }
        return bestOffset
    }

    /// Two-letter code when the language is one the model was trained on;
    /// nil lets the 2.0 checkpoints detect it.
    static let supportedLanguageCodes: Set<String> = [
        "en", "fr", "de", "es", "it", "pt", "nl", "pl", "el", "ar", "ja", "zh", "vi", "ko"
    ]

    static func languageCode(forLocaleIdentifier identifier: String?) -> String? {
        guard let identifier, !identifier.isEmpty else { return nil }
        let code = (Locale(identifier: identifier).language.languageCode?.identifier
            ?? identifier.split(whereSeparator: { $0 == "-" || $0 == "_" }).first.map(String.init))?
            .lowercased()
        guard let code, supportedLanguageCodes.contains(code) else { return nil }
        return code
    }
}

/// Reads the recognizer's extracted audio file a range at a time, so an hour
/// of audio is never held in memory at once.
nonisolated final class CohereTranscribeFileAudioReader: CohereTranscribeAudioReading, @unchecked Sendable {
    private let file: AVAudioFile
    private let lock = NSLock()

    init(audioURL: URL) throws {
        let file = try AVAudioFile(forReading: audioURL)
        guard Int(file.processingFormat.sampleRate.rounded()) == CohereTranscribeRecognitionRuntime.sampleRate,
              file.processingFormat.channelCount >= 1 else {
            throw CohereTranscribeRecognitionError.unsupportedAudioFormat
        }
        self.file = file
    }

    func samples(in range: RecognitionTimeRange) throws -> [Float] {
        try lock.withLock {
            let rate = file.processingFormat.sampleRate
            let startFrame = max(0, min(file.length, AVAudioFramePosition((range.start * rate).rounded())))
            let endFrame = max(startFrame, min(file.length, AVAudioFramePosition((range.end * rate).rounded())))
            let frameCount = AVAudioFrameCount(endFrame - startFrame)
            guard frameCount > 0 else { return [] }
            guard let buffer = AVAudioPCMBuffer(
                pcmFormat: file.processingFormat, frameCapacity: frameCount
            ) else {
                throw CohereTranscribeRecognitionError.unsupportedAudioFormat
            }
            file.framePosition = startFrame
            try file.read(into: buffer, frameCount: frameCount)
            guard let channels = buffer.floatChannelData else {
                throw CohereTranscribeRecognitionError.unsupportedAudioFormat
            }
            let length = Int(buffer.frameLength)
            let channelCount = Int(buffer.format.channelCount)
            var output = [Float](repeating: 0, count: length)
            for channel in 0 ..< channelCount {
                let source = channels[channel]
                for index in 0 ..< length { output[index] += source[index] }
            }
            if channelCount > 1 {
                let scale = 1 / Float(channelCount)
                for index in 0 ..< length { output[index] *= scale }
            }
            return output
        }
    }
}

/// The real model call: FluidAudio's `CoherePipeline` over a directory the
/// installer verified. `loadModels` only reads that directory; the SDK's
/// download API is never called.
nonisolated struct FluidAudioCohereWindowDecoder: CohereTranscribeWindowDecoding {
    private let models: CoherePipeline.LoadedModels
    private let pipeline = CoherePipeline()

    static func load(
        modelID: CohereTranscribeModelID,
        verifiedDirectory: URL
    ) async throws -> FluidAudioCohereWindowDecoder {
        let model: CohereAsrConfig.Model
        switch modelID {
        case .transcribe2Nano: model = .transcribe2Nano
        case .transcribe2: model = .transcribe2
        }
        do {
            let models = try await CoherePipeline.loadModels(
                encoderDir: verifiedDirectory,
                decoderDir: verifiedDirectory,
                vocabDir: verifiedDirectory,
                model: model,
                // Neural Engine only: the GPU path materialises the encoder at
                // full precision and costs gigabytes (SDK documentation).
                encoderComputeUnits: .cpuAndNeuralEngine,
                decoderComputeUnits: .cpuAndNeuralEngine
            )
            return FluidAudioCohereWindowDecoder(models: models)
        } catch {
            throw CohereTranscribeRecognitionError.modelLoadFailed
        }
    }

    private init(models: CoherePipeline.LoadedModels) {
        self.models = models
    }

    func decode(
        samples: [Float],
        languageCode: String?,
        antiLoop: Bool
    ) async throws -> CohereTranscribeWindowResult {
        do {
            let result = try await pipeline.transcribe(
                audio: samples,
                models: models,
                language: languageCode.flatMap(CohereAsrConfig.Language.init(rawValue:)),
                transcriptMode: .verbatim,
                repetitionPenalty: antiLoop ? 1.1 : nil,
                noRepeatNgram: antiLoop ? 3 : nil
            )
            return CohereTranscribeWindowResult(
                text: result.text,
                reachedTokenLimit: result.cappedWindows > 0
            )
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw CohereTranscribeRecognitionError.decodeFailed
        }
    }
}

extension CohereTranscribeRecognitionRuntime {
    static func splittingSpeechRanges(
        _ ranges: [RecognitionTimeRange],
        atCutBoundaries cutBoundaryTimes: [TimeInterval],
        duration: TimeInterval,
        minimumPieceDuration: TimeInterval = 0.25
    ) -> [RecognitionTimeRange] {
        let cuts = cutBoundaryTimes
            .filter { $0.isFinite && $0 > 0 && $0 < duration }
            .sorted()
        guard !cuts.isEmpty, !ranges.isEmpty else { return ranges }
        var result: [RecognitionTimeRange] = []
        result.reserveCapacity(ranges.count)
        for range in ranges {
            var cursor = range.start
            let interiorCuts = cuts.filter {
                $0 >= cursor + minimumPieceDuration && $0 <= range.end - minimumPieceDuration
            }
            for cut in interiorCuts {
                result.append(RecognitionTimeRange(start: cursor, end: cut))
                cursor = cut
            }
            if range.end > cursor {
                result.append(RecognitionTimeRange(start: cursor, end: range.end))
            }
        }
        return result
    }
}
