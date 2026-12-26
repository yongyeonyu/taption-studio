@preconcurrency import AVFoundation
import CoreMedia
import Foundation
import TaptionSpeechRuntimeKit
#if canImport(Speech)
import Speech
#endif

nonisolated struct AppleSpeechTranscriberRecognitionOutput: Equatable, Sendable {
    let chunks: [AppleSpeechTranscriptionChunk]
    let resolvedLocaleIdentifier: String
    let assetStatusBeforeRecognition: String
    let installedAssetsDuringRecognition: Bool
    let elapsed: TimeInterval
    /// Final results the analyzer published, before `finalizedChunks` sorting and
    /// de-duplication. The gap between this and `chunks.count` is what the app
    /// discarded, and it feeds `stt_window_accuracy_probe`.
    let producedChunkCount: Int
    /// Media seconds the analyzer was given, measured from the audio file itself.
    let analyzedDurationSeconds: TimeInterval
    /// Whether the transcriber preset asked for per-token confidence. When this
    /// is false, `mean_confidence` in the probe has no samples and the drift
    /// indicator is unavailable for this engine.
    let confidenceAttributeRequested: Bool
    /// Word-level timings (populated by cloud STT engines with word granularities)
    /// so cut-boundary word splitting avoids cloning straddling subtitle text.
    var wordTimings: [SubtitleWordTiming] = []

    init(
        chunks: [AppleSpeechTranscriptionChunk],
        resolvedLocaleIdentifier: String,
        assetStatusBeforeRecognition: String,
        installedAssetsDuringRecognition: Bool,
        elapsed: TimeInterval,
        producedChunkCount: Int = 0,
        analyzedDurationSeconds: TimeInterval = 0,
        confidenceAttributeRequested: Bool = false,
        wordTimings: [SubtitleWordTiming] = []
    ) {
        self.chunks = chunks
        self.resolvedLocaleIdentifier = resolvedLocaleIdentifier
        self.assetStatusBeforeRecognition = assetStatusBeforeRecognition
        self.installedAssetsDuringRecognition = installedAssetsDuringRecognition
        self.elapsed = elapsed
        self.producedChunkCount = producedChunkCount
        self.analyzedDurationSeconds = analyzedDurationSeconds
        self.confidenceAttributeRequested = confidenceAttributeRequested
        self.wordTimings = wordTimings
    }
}

nonisolated enum AppleSpeechTranscriberRecognitionError: Error, Equatable, Sendable {
    case requiresIOS26
    case frameworkUnavailable
    case permissionDenied
    case unsupportedLocale(String)
    case unsupportedAssets
    case assetInstallationUnavailable
    case assetInstallationIncomplete(String)
}

extension AppleSpeechTranscriberRecognitionError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .requiresIOS26:
            return "Apple SpeechTranscriber requires iOS 26 or later."
        case .frameworkUnavailable:
            return "Apple SpeechTranscriber is unavailable on this device."
        case .permissionDenied:
            return "Speech Recognition permission is required for Apple SpeechTranscriber."
        case .unsupportedLocale(let identifier):
            return "Apple SpeechTranscriber does not support \(identifier)."
        case .unsupportedAssets:
            return "Apple Speech assets are unavailable for the selected language."
        case .assetInstallationUnavailable:
            return "Apple Speech assets could not be prepared."
        case .assetInstallationIncomplete(let status):
            return "Apple Speech asset installation did not complete (\(status))."
        }
    }
}

/// Apple `SpeechAnalyzer` + `SpeechTranscriber` runtime for 자동 자막.
///
/// ## Long-form windowing — what this API actually allows (iOS 26.5 SDK)
///
/// Verified against
/// `iPhoneOS26.5.sdk/System/Library/Frameworks/Speech.framework/Modules/Speech.swiftmodule/arm64e-apple-ios.swiftinterface`
/// and https://developer.apple.com/documentation/speech/speechanalyzer .
///
/// Today this runtime hands Apple the whole file and Apple does all long-form
/// segmentation internally; `result.range` is the only window information the
/// app ever sees. These are the control points that exist if that is ever
/// changed, and the ones that do not:
///
/// 1. **Restarting the analyzer per window — available.**
///    `start(inputSequence:)` / `start(inputAudioFile:finishAfterFile:)` may be
///    called again: "This method stops the autonomous analysis of the previous
///    input sequence." and "To end the analysis of that input only and start
///    analysis of different input, call one of the `start` methods again."
///    A *fresh* `SpeechAnalyzer` + `SpeechTranscriber` per window is what resets
///    decoder context; reusing one analyzer across `start` calls does not.
///
/// 2. **Splitting the audio feed — available, and it is the only way to keep
///    absolute media time.** `AnalyzerInput(buffer:bufferStartTime:)` carries an
///    explicit time-code: "When you resume analysis with a later
///    `AVAudioPCMBuffer` buffer, you may need to supply the correct time-code to
///    account for skipped audio. To do this, pass the time-code of the later
///    buffer as the `bufferStartTime` parameter." Feeding a window through
///    `start(inputSequence:)` with stamped buffers therefore yields
///    `result.range` values already on the project timeline.
///    Caveat: buffers must already be in a module-compatible format
///    (`SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith:)`); the
///    `AnalyzerInputConverter` helper in Apple's current docs is **not** in the
///    26.5 SDK, so any buffer path must convert with `AVAudioConverter` itself.
///
/// 3. **Choosing the finalization boundary — available.** `finalize(through:)`
///    forces results up to an exact time-code ("Finalizes up to and including the
///    given time-code"), `finalizeAndFinish(through:)` ends the session there,
///    and `cancelAnalysis(before:)` discards earlier work. That is precisely the
///    hysteresis lever: feed window + overlap, finalize at the window edge.
///
/// 4. **Post-processing `result.range` — always available**, and it is what this
///    file does now (`finalizedChunks`).
///
/// 5. **Not available:** there is no API to set Apple's internal long-form window
///    length, no way to read where Apple placed its own seams, and no
///    per-analyzer context reset short of building a new analyzer. The analyzer
///    also "can only analyze one input sequence at a time", so windows must run
///    sequentially unless separate analyzers are created (bounded by the system
///    concurrent-analysis limit; `Options.ignoresResourceLimits` does not exist
///    in the 26.5 SDK).
///
/// App-controlled windowing is therefore implementable, but it is not adopted
/// here: replacing Apple's own long-form handling has to be proven better on a
/// long real-speech fixture first, and no such fixture exists in this workspace.
/// Until then this runtime measures the current path instead of changing it —
/// see `STTWindowAccuracyProbe`.
actor AppleSpeechTranscriberRecognitionRuntime {
    func transcribe(
        audioURL: URL,
        requestedLocaleIdentifier: String,
        jobID: UUID = UUID(),
        mediaDurationSeconds: TimeInterval = 0,
        vadSpeechRanges: [RecognitionTimeRange] = [],
        cutBoundaryTimes: [TimeInterval] = [],
        scratchDirectory: URL? = nil
    ) async throws -> AppleSpeechTranscriberRecognitionOutput {
        guard AppleSpeechTranscriberModelAvailability.currentStatus != .requiresIOS26 else {
            throw AppleSpeechTranscriberRecognitionError.requiresIOS26
        }
        #if canImport(Speech)
        if #available(iOS 26.0, *) {
            return try await transcribeOnIOS26(
                audioURL: audioURL,
                requestedLocaleIdentifier: requestedLocaleIdentifier,
                jobID: jobID,
                requestedMediaDurationSeconds: mediaDurationSeconds,
                vadSpeechRanges: vadSpeechRanges,
                cutBoundaryTimes: cutBoundaryTimes,
                scratchDirectory: scratchDirectory
            )
        }
        #endif
        throw AppleSpeechTranscriberRecognitionError.frameworkUnavailable
    }

    #if canImport(Speech)
    @available(iOS 26.0, *)
    private func transcribeOnIOS26(
        audioURL: URL,
        requestedLocaleIdentifier: String,
        jobID: UUID,
        requestedMediaDurationSeconds: TimeInterval,
        vadSpeechRanges: [RecognitionTimeRange],
        cutBoundaryTimes: [TimeInterval],
        scratchDirectory: URL?
    ) async throws -> AppleSpeechTranscriberRecognitionOutput {
        guard SpeechTranscriber.isAvailable else {
            throw AppleSpeechTranscriberRecognitionError.frameworkUnavailable
        }

        let requestedLocale = Locale(identifier: requestedLocaleIdentifier)
        guard let supportedLocale = await SpeechTranscriber.supportedLocale(
            equivalentTo: requestedLocale
        ) else {
            throw AppleSpeechTranscriberRecognitionError.unsupportedLocale(
                requestedLocaleIdentifier
            )
        }

        let started = ProcessInfo.processInfo.systemUptime
        let preset = Self.recognitionPreset
        let transcriber = SpeechTranscriber(
            locale: supportedLocale,
            transcriptionOptions: preset.transcriptionOptions,
            reportingOptions: preset.reportingOptions,
            attributeOptions: preset.attributeOptions
        )
        let modules: [any SpeechModule] = [transcriber]
        let initialAssetStatus = await AssetInventory.status(forModules: modules)
        guard initialAssetStatus != .unsupported else {
            throw AppleSpeechTranscriberRecognitionError.unsupportedAssets
        }

        var installedAssetsDuringRecognition = false
        var reservedBeforeInstallCheck = false
        if initialAssetStatus != .installed {
            if let installationRequest = try await AssetInventory.assetInstallationRequest(
                supporting: modules
            ) {
                try await installationRequest.downloadAndInstall()
                installedAssetsDuringRecognition = true
            } else {
                // No download left means the system already holds the model
                // (for example installed by another app); this app still
                // needs its own locale reservation before it reads installed.
                reservedBeforeInstallCheck = try await AssetInventory.reserve(locale: supportedLocale)
                let reservedStatus = await AssetInventory.status(forModules: modules)
                guard reservedStatus == .installed else {
                    if reservedBeforeInstallCheck {
                        _ = await AssetInventory.release(reservedLocale: supportedLocale)
                    }
                    throw AppleSpeechTranscriberRecognitionError.assetInstallationIncomplete(
                        "no_request initial=\(Self.assetStatusLabel(initialAssetStatus)) reserved=\(Self.assetStatusLabel(reservedStatus))"
                    )
                }
            }
        }

        let installedAssetStatus = await AssetInventory.status(forModules: modules)
        guard installedAssetStatus == .installed else {
            throw AppleSpeechTranscriberRecognitionError.assetInstallationIncomplete(
                Self.assetStatusLabel(installedAssetStatus)
            )
        }

        let reservedLocale = try await AssetInventory.reserve(locale: supportedLocale)
            || reservedBeforeInstallCheck
        do {
            let fileDuration: TimeInterval = (try? AVAudioFile(forReading: audioURL))
                .map(Self.duration(of:)) ?? 0
            let effectiveDuration = max(requestedMediaDurationSeconds, fileDuration)
            let segments = LongFormSTTSegmentPlanner.segments(
                duration: effectiveDuration,
                vadSpeechRanges: vadSpeechRanges,
                cutBoundaryTimes: cutBoundaryTimes,
                maximumSegmentDuration: 240,
                minimumSegmentDuration: 1.5
            )
            let output: AppleSpeechTranscriberRecognitionOutput
            if segments.count <= 1 {
                output = try await analyze(
                    audioURL: audioURL,
                    transcriber: transcriber,
                    modules: modules,
                    resolvedLocaleIdentifier: supportedLocale.identifier,
                    assetStatusBeforeRecognition: Self.assetStatusLabel(initialAssetStatus),
                    installedAssetsDuringRecognition: installedAssetsDuringRecognition,
                    started: started,
                    jobID: jobID,
                    requestedMediaDurationSeconds: requestedMediaDurationSeconds
                )
            } else {
                let sliceDir = (scratchDirectory ?? audioURL.deletingLastPathComponent())
                    .appendingPathComponent("AppleSpeechSlices-\(UUID().uuidString)", isDirectory: true)
                try? FileManager.default.createDirectory(at: sliceDir, withIntermediateDirectories: true)
                defer { try? FileManager.default.removeItem(at: sliceDir) }
                let extractor = WhisperRecognitionMediaAudioExtractor()
                var allChunks: [AppleSpeechTranscriptionChunk] = []
                var producedTotal = 0
                var analyzedTotal: TimeInterval = 0
                for segment in segments {
                    try Task.checkCancellation()
                    let slice = try await extractor.extractAudio(
                        request: WhisperRecognitionAudioExtractionRequest(
                            sourceMediaURL: audioURL,
                            outputDirectory: sliceDir,
                            maximumDuration: segment.duration,
                            startTime: segment.start,
                            preprocessingMode: .filterOff
                        )
                    )
                    defer {
                        for url in slice.temporaryAudioURLs {
                            try? FileManager.default.removeItem(at: url)
                        }
                    }
                    let sliceTranscriber = SpeechTranscriber(
                        locale: supportedLocale,
                        transcriptionOptions: preset.transcriptionOptions,
                        reportingOptions: preset.reportingOptions,
                        attributeOptions: preset.attributeOptions
                    )
                    let sliceOutput = try await analyze(
                        audioURL: slice.audioURL,
                        transcriber: sliceTranscriber,
                        modules: [sliceTranscriber],
                        resolvedLocaleIdentifier: supportedLocale.identifier,
                        assetStatusBeforeRecognition: Self.assetStatusLabel(initialAssetStatus),
                        installedAssetsDuringRecognition: installedAssetsDuringRecognition,
                        started: started,
                        jobID: jobID,
                        requestedMediaDurationSeconds: segment.duration
                    )
                    producedTotal += sliceOutput.producedChunkCount
                    analyzedTotal += sliceOutput.analyzedDurationSeconds
                    let offset = slice.sourceStartTime
                    allChunks.append(contentsOf: sliceOutput.chunks.compactMap { chunk in
                        let start = min(max(segment.start, offset + chunk.startTime), segment.end)
                        let end = min(max(start, offset + chunk.endTime), segment.end)
                        guard end > start else { return nil }
                        return AppleSpeechTranscriptionChunk(
                            startTime: start,
                            endTime: end,
                            text: chunk.text,
                            isFinal: chunk.isFinal,
                            confidence: chunk.confidence,
                            speaker: chunk.speaker,
                            backend: chunk.backend,
                            localeIdentifier: chunk.localeIdentifier
                        )
                    })
                }
                let finalized = Self.finalizedChunks(allChunks)
                output = AppleSpeechTranscriberRecognitionOutput(
                    chunks: finalized,
                    resolvedLocaleIdentifier: supportedLocale.identifier,
                    assetStatusBeforeRecognition: Self.assetStatusLabel(initialAssetStatus),
                    installedAssetsDuringRecognition: installedAssetsDuringRecognition,
                    elapsed: max(0, ProcessInfo.processInfo.systemUptime - started),
                    producedChunkCount: producedTotal,
                    analyzedDurationSeconds: analyzedTotal,
                    confidenceAttributeRequested: Self.presetRequestsConfidence
                )
            }
            if reservedLocale {
                _ = await AssetInventory.release(reservedLocale: supportedLocale)
            }
            return output
        } catch {
            if reservedLocale {
                _ = await AssetInventory.release(reservedLocale: supportedLocale)
            }
            throw error
        }
    }

    @available(iOS 26.0, *)
    private func analyze(
        audioURL: URL,
        transcriber: SpeechTranscriber,
        modules: [any SpeechModule],
        resolvedLocaleIdentifier: String,
        assetStatusBeforeRecognition: String,
        installedAssetsDuringRecognition: Bool,
        started: TimeInterval,
        jobID: UUID,
        requestedMediaDurationSeconds: TimeInterval
    ) async throws -> AppleSpeechTranscriberRecognitionOutput {
        let analyzer = SpeechAnalyzer(
            modules: modules,
            options: SpeechAnalyzer.Options(
                priority: .userInitiated,
                modelRetention: .whileInUse
            )
        )
        let audioFile = try AVAudioFile(forReading: audioURL)
        let analyzedDuration = Self.duration(of: audioFile)
        let resultsTask = Task {
            var chunks: [AppleSpeechTranscriptionChunk] = []
            for try await result in transcriber.results {
                try Task.checkCancellation()
                guard result.isFinal else { continue }
                let start = CMTimeGetSeconds(result.range.start)
                let duration = CMTimeGetSeconds(result.range.duration)
                let text = String(result.text.characters)
                chunks.append(
                    AppleSpeechTranscriptionChunk(
                        startTime: start,
                        endTime: start + max(0, duration),
                        text: text,
                        isFinal: true,
                        confidence: Self.meanConfidence(of: result.text),
                        backend: .speechTranscriber,
                        localeIdentifier: resolvedLocaleIdentifier
                    )
                )
            }
            return chunks
        }

        let chunks: [AppleSpeechTranscriptionChunk]
        do {
            chunks = try await withTaskCancellationHandler {
                try await analyzer.start(
                    inputAudioFile: audioFile,
                    finishAfterFile: true
                )
                let collected = try await resultsTask.value
                try Task.checkCancellation()
                return collected
            } onCancel: {
                resultsTask.cancel()
                Task {
                    await analyzer.cancelAndFinishNow()
                }
            }
        } catch {
            resultsTask.cancel()
            await analyzer.cancelAndFinishNow()
            throw error
        }

        let finalizedChunks = Self.finalizedChunks(chunks)
        Self.recordWindowAccuracyProbe(
            jobID: jobID,
            producedChunks: chunks,
            finalizedChunks: finalizedChunks,
            mediaDurationSeconds: max(requestedMediaDurationSeconds, analyzedDuration)
        )
        return AppleSpeechTranscriberRecognitionOutput(
            chunks: finalizedChunks,
            resolvedLocaleIdentifier: resolvedLocaleIdentifier,
            assetStatusBeforeRecognition: assetStatusBeforeRecognition,
            installedAssetsDuringRecognition: installedAssetsDuringRecognition,
            elapsed: max(0, ProcessInfo.processInfo.systemUptime - started),
            producedChunkCount: chunks.count,
            analyzedDurationSeconds: analyzedDuration,
            confidenceAttributeRequested: Self.presetRequestsConfidence
        )
    }

    /// `.timeIndexedTranscriptionWithAlternatives` plus the confidence
    /// attribute.
    ///
    /// The 2026-07-28 device run proved the stock preset does not populate
    /// confidence: every `stt_window_accuracy_probe` record for
    /// `apple_speech_transcriber` carried `confidence_sample_count: 0`, which
    /// left the drift half of the diagnosis blind for this engine.
    ///
    /// Why this is safe to add. `SpeechTranscriber` splits its configuration
    /// into three disjoint sets, and Apple documents them separately:
    ///   • `transcriptionOptions` — "options relating to the text of the
    ///     transcription",
    ///   • `reportingOptions` — "options relating to the transcriber's result
    ///     delivery",
    ///   • `attributeOptions` — "options relating to the attributes of the
    ///     transcription", where `.transcriptionConfidence` "Includes confidence
    ///     attributes in a transcription's attributed string."
    /// https://developer.apple.com/documentation/speech/speechtranscriber/resultattributeoption
    /// https://developer.apple.com/documentation/speech/speechtranscriber/init(locale:transcriptionoptions:reportingoptions:attributeoptions:)
    ///
    /// Only the attribute set is changed here, and it is derived from the same
    /// preset — the text-affecting and delivery-affecting sets are copied
    /// verbatim — so the recognized text cannot move even if the documentation
    /// were read too generously.
    @available(iOS 26.0, *)
    nonisolated static var recognitionPreset: SpeechTranscriber.Preset {
        let base = SpeechTranscriber.Preset.timeIndexedTranscriptionWithAlternatives
        return SpeechTranscriber.Preset(
            transcriptionOptions: base.transcriptionOptions,
            reportingOptions: base.reportingOptions,
            attributeOptions: base.attributeOptions.union([.transcriptionConfidence])
        )
    }

    @available(iOS 26.0, *)
    private nonisolated static var presetRequestsConfidence: Bool {
        recognitionPreset.attributeOptions.contains(.transcriptionConfidence)
    }

    /// Length-weighted mean of the per-run confidence attribute.
    ///
    /// Read defensively: the attribute is only present when the active preset
    /// asked for `.transcriptionConfidence`, and reading a missing
    /// `AttributedStringKey` simply yields `nil`. Nothing about the recognition
    /// configuration is changed to obtain it, so this cannot alter transcription
    /// output; when the attribute is absent the probe reports zero confidence
    /// samples instead of inventing a number.
    @available(iOS 26.0, *)
    private nonisolated static func meanConfidence(
        of text: AttributedString
    ) -> Double? {
        var weightedSum: Double = 0
        var totalWeight: Double = 0
        for run in text.runs {
            guard let confidence = run[
                AttributeScopes.SpeechAttributes.ConfidenceAttribute.self
            ], confidence.isFinite else { continue }
            let weight = Double(text[run.range].characters.count)
            guard weight > 0 else { continue }
            weightedSum += confidence * weight
            totalWeight += weight
        }
        guard totalWeight > 0 else { return nil }
        return weightedSum / totalWeight
    }

    private nonisolated static func duration(of audioFile: AVAudioFile) -> TimeInterval {
        let sampleRate = audioFile.processingFormat.sampleRate
        guard sampleRate > 0 else { return 0 }
        return max(0, Double(audioFile.length) / sampleRate)
    }

    @available(iOS 26.0, *)
    private nonisolated static func assetStatusLabel(
        _ status: AssetInventory.Status
    ) -> String {
        switch status {
        case .unsupported:
            return "unsupported"
        case .supported:
            return "supported"
        case .downloading:
            return "downloading"
        case .installed:
            return "installed"
        @unknown default:
            return "unknown"
        }
    }
    #endif

    nonisolated static func finalizedChunks(
        _ chunks: [AppleSpeechTranscriptionChunk]
    ) -> [AppleSpeechTranscriptionChunk] {
        var seen = Set<String>()
        return chunks
            .filter { chunk in
                chunk.isFinal
                    && chunk.startTime.isFinite
                    && chunk.endTime.isFinite
                    && chunk.endTime >= chunk.startTime
                    && !chunk.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
            .sorted { lhs, rhs in
                if lhs.startTime != rhs.startTime {
                    return lhs.startTime < rhs.startTime
                }
                if lhs.endTime != rhs.endTime {
                    return lhs.endTime < rhs.endTime
                }
                return lhs.text < rhs.text
            }
            .filter { chunk in
                let key = [
                    String(format: "%.6f", chunk.startTime),
                    String(format: "%.6f", chunk.endTime),
                    chunk.text
                ].joined(separator: "|")
                return seen.insert(key).inserted
            }
    }

    /// The 자동 자막 window strategy label for this engine. Apple owns the
    /// segmentation; the app supplies none.
    nonisolated static let windowStrategyLabel = "apple_internal_long_form"

    nonisolated static func probeCue(
        _ chunk: AppleSpeechTranscriptionChunk
    ) -> STTWindowAccuracyProbeCue {
        STTWindowAccuracyProbeCue(
            start: chunk.startTime,
            end: chunk.endTime,
            text: chunk.text,
            confidence: chunk.confidence
        )
    }

    /// Baseline measurement for the Apple path.
    ///
    /// `SpeechTranscriber` never reports where it placed its own long-form
    /// boundaries, so there are no engine windows to report. The transcript is
    /// instead bucketed onto a fixed analysis grid the same length as the
    /// Whisper window, and every record is tagged `window_source =
    /// measurement_grid` so no reader mistakes a bucket edge for a decode edge.
    /// What the grid does measure honestly is *where along a long media file*
    /// duplicates, drops and low confidence concentrate — which is the owner's
    /// actual report ("accuracy falls off as the video gets longer").
    nonisolated static func recordWindowAccuracyProbe(
        jobID: UUID,
        producedChunks: [AppleSpeechTranscriptionChunk],
        finalizedChunks: [AppleSpeechTranscriptionChunk],
        mediaDurationSeconds: TimeInterval,
        probe: STTWindowAccuracyProbe = .shared
    ) {
        let producedCues = producedChunks.map(probeCue)
        let mergedCues = finalizedChunks.map(probeCue)
        let measuredDuration = max(
            mediaDurationSeconds,
            mergedCues.map(\.end).max() ?? 0
        )
        let grid = STTWindowAccuracyProbeStatistics.measurementGrid(
            mediaDuration: measuredDuration
        )
        for window in grid {
            probe.record(
                jobID: jobID,
                engine: .apple,
                modelID: WhisperRecognitionModelID.appleSpeechTranscriber.rawValue,
                windowStrategy: windowStrategyLabel,
                windowSource: .measurementGrid,
                windowDurationSeconds: window.duration,
                vadWindowPolicy: "engine_internal",
                plannedWindowCount: grid.count,
                window: window,
                producedCues: STTWindowAccuracyProbeStatistics.cues(
                    producedCues,
                    intersecting: window
                ),
                mergedCues: STTWindowAccuracyProbeStatistics.cues(
                    mergedCues,
                    intersecting: window
                ),
                mediaDurationSeconds: measuredDuration
            )
        }
        probe.finish(jobID: jobID)
    }
}
