import CoreML
import Foundation
@preconcurrency import WhisperKit

public struct SpeechRuntimePreparationResult: Equatable, Sendable {
    public let elapsed: TimeInterval
    public let cacheHit: Bool
    public let joinedInFlight: Bool

    public init(elapsed: TimeInterval, cacheHit: Bool, joinedInFlight: Bool = false) {
        self.elapsed = max(0, elapsed)
        self.cacheHit = cacheHit
        self.joinedInFlight = joinedInFlight
    }
}

public struct SpeechRuntimeComputePolicy: Equatable, Sendable {
    public let melCompute: String
    public let audioEncoderCompute: String
    public let textDecoderCompute: String

    public static let continuedAnalysisSafe = SpeechRuntimeComputePolicy(
        melCompute: "cpu_and_neural_engine",
        audioEncoderCompute: "cpu_and_neural_engine",
        textDecoderCompute: "cpu_and_neural_engine"
    )

    fileprivate var modelComputeOptions: ModelComputeOptions {
        ModelComputeOptions(
            melCompute: .cpuAndNeuralEngine,
            audioEncoderCompute: .cpuAndNeuralEngine,
            textDecoderCompute: .cpuAndNeuralEngine
        )
    }
}

public struct SpeechRuntimeDecodingOptions: Equatable, Sendable {
    public let languageCode: String?
    public let workerCount: Int
    public let promptTokens: [Int]?
    public let wordTimestamps: Bool
    public let firstTokenLogProbabilityThreshold: Float?
    public let timestampRulesSampleBegin: Int?

    public init(
        languageCode: String?,
        workerCount: Int,
        promptTokens: [Int]? = nil,
        wordTimestamps: Bool = false,
        firstTokenLogProbabilityThreshold: Float? = -1.5,
        timestampRulesSampleBegin: Int? = nil
    ) {
        self.languageCode = languageCode
        self.workerCount = max(1, workerCount)
        self.promptTokens = promptTokens?.isEmpty == false ? promptTokens : nil
        self.wordTimestamps = wordTimestamps
        self.firstTokenLogProbabilityThreshold = firstTokenLogProbabilityThreshold
        self.timestampRulesSampleBegin = timestampRulesSampleBegin
    }
}

public struct SpeechRuntimeDecodingOptionAudit: Equatable, Sendable {
    public let usePrefillPrompt: Bool
    public let promptTokenCount: Int
    public let firstTokenLogProbabilityThreshold: Float?
    public let logProbabilityThreshold: Float?
    public let compressionRatioThreshold: Float?
    public let noSpeechThreshold: Float?
    public let workerCount: Int
    public let withoutTimestamps: Bool
    public let wordTimestamps: Bool
}

public struct SpeechRuntimeWordTiming: Equatable, Sendable {
    public let text: String
    public let tokenIDs: [Int]
    public let start: TimeInterval
    public let end: TimeInterval
    public let probability: Double

    public init(
        text: String,
        tokenIDs: [Int],
        start: TimeInterval,
        end: TimeInterval,
        probability: Double
    ) {
        let safeStart = start.isFinite ? max(0, start) : 0
        self.text = text
        self.tokenIDs = tokenIDs
        self.start = safeStart
        self.end = end.isFinite ? max(safeStart, end) : safeStart
        self.probability = probability.isFinite ? min(1, max(0, probability)) : 0
    }
}

public struct SpeechRuntimeDecodedSegment: Equatable, Sendable {
    public let start: TimeInterval
    public let end: TimeInterval
    public let text: String
    public let averageLogProbability: Double
    public let noSpeechProbability: Double
    public let wordTimings: [SpeechRuntimeWordTiming]
    public let wordTokenCount: Int

    public init(
        start: TimeInterval,
        end: TimeInterval,
        text: String,
        averageLogProbability: Double = 0,
        noSpeechProbability: Double = 0,
        wordTimings: [SpeechRuntimeWordTiming] = [],
        wordTokenCount: Int = 0
    ) {
        let safeStart = start.isFinite ? max(0, start) : 0
        self.start = safeStart
        self.end = end.isFinite ? max(safeStart, end) : safeStart
        self.text = text
        self.averageLogProbability = averageLogProbability.isFinite ? averageLogProbability : 0
        self.noSpeechProbability = noSpeechProbability.isFinite ? noSpeechProbability : 0
        self.wordTimings = wordTimings
        self.wordTokenCount = max(0, wordTokenCount)
    }

    public var hasText: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

public struct SpeechRuntimeDecodeTimings: Equatable, Sendable {
    public let audioLoadingElapsed: TimeInterval?
    public let logmelElapsed: TimeInterval?
    public let encodingElapsed: TimeInterval?
    public let decodingLoopElapsed: TimeInterval?
    public let decodingWindowingElapsed: TimeInterval?
    public let wordTimestampsElapsed: TimeInterval?
    public let fullPipelineElapsed: TimeInterval?
    public let realTimeFactor: Double?
    public let encodingRunCount: Int?
    public let decodingLoopCount: Int?
    public let decodingFallbackCount: Int?
    public let timestampAlignmentRunCount: Int?
    public let inputAudioSeconds: TimeInterval?
}

public struct SpeechRuntimeDecodeResult: Equatable, Sendable {
    public let segments: [SpeechRuntimeDecodedSegment]
    public let timings: SpeechRuntimeDecodeTimings?

    public init(
        segments: [SpeechRuntimeDecodedSegment],
        timings: SpeechRuntimeDecodeTimings?
    ) {
        self.segments = segments
        self.timings = timings
    }
}

public struct SpeechRuntimeLanguageDetection: Equatable, Sendable {
    public let languageCode: String
    public let probabilities: [String: Float]

    public init(languageCode: String, probabilities: [String: Float]) {
        self.languageCode = languageCode
        self.probabilities = probabilities
    }
}

public enum SpeechRuntimeDecoderFailure: Error, Equatable, Sendable {
    case transcriptionFailed(String)
}

public actor SpeechRuntimeDecoder {
    public static let shared = SpeechRuntimeDecoder()
    public static let defaultSpecialTokenBegin = 50_257
    public static let computePolicy = SpeechRuntimeComputePolicy.continuedAnalysisSafe

    // The handle crosses the preparation-cache actor only. Decoder operations
    // retain their existing owner here; the cache never invokes the model.
    private struct PreparedModel: @unchecked Sendable {
        let kit: WhisperKit
    }
    private let preparedModels = SpeechRuntimePreparedModelCache<PreparedModel>()
    private let tokenizerFolder: URL
    private typealias TranscribeOutput = [Result<SpeechRuntimeDecodeResult, SpeechRuntimeDecoderFailure>]
    // REL1116ALL: the last queued decode. Actor reentrancy otherwise lets a
    // second `transcribe` overlap the first on the shared kit, and the first
    // run's cleanup then clears the second run's callback and logits filters.
    private var transcribeTail: Task<TranscribeOutput, Error>?

    /// Hub download base for WhisperKit tokenizer snapshots. WhisperKit falls back
    /// to a `huggingface` folder inside Documents when no folder is given, exposing model
    /// cache in Files; the app keeps it in private Application Support instead.
    public static func defaultTokenizerFolderURL(fileManager: FileManager = .default) -> URL {
        let root = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return root.resolvingSymlinksInPath().appendingPathComponent("huggingface", isDirectory: true)
    }

    public init(tokenizerFolder: URL? = nil) {
        self.tokenizerFolder = tokenizerFolder ?? Self.defaultTokenizerFolderURL()
    }

    public static func downloadModel(
        variant: String,
        downloadBase: URL,
        repository: String,
        revision: String? = nil
    ) async throws -> URL {
        if let revision {
            // `WhisperKit.download` always follows `main`. A pinned revision
            // resolves the variant folder and snapshots it at that commit.
            let hub = HubApiWrapper(downloadBase: downloadBase, useBackgroundSession: false)
            let repo = HubApiWrapper.Repo(id: repository)
            let glob = "*\(variant)/*"
            let files = try await hub.getFilenames(from: repo, revision: revision, matching: [glob])
            let folders = Set(files.compactMap { $0.components(separatedBy: "/").first })
            guard folders.count == 1, let folder = folders.first else {
                throw CocoaError(.fileNoSuchFile)
            }
            let root = try await hub.snapshot(from: repo, revision: revision, matching: [glob])
            return root.appending(path: folder)
        }
        return try await WhisperKit.download(
            variant: variant,
            downloadBase: downloadBase,
            useBackgroundSession: false,
            from: repository
        )
    }

    public func prepareModel(from modelFolder: URL) async throws -> SpeechRuntimePreparationResult {
        let started = ProcessInfo.processInfo.systemUptime
        let result = try await whisperKit(for: modelFolder)
        return SpeechRuntimePreparationResult(
            elapsed: ProcessInfo.processInfo.systemUptime - started,
            cacheHit: result.cacheHit,
            joinedInFlight: result.joinedInFlight
        )
    }

    public func clearCachedModel(at modelFolder: URL? = nil) async {
        await preparedModels.invalidate(key: modelFolder?.standardizedFileURL.path)
    }

    @discardableResult
    public func releaseCachedModelForMemoryPressure(stage: String) async -> Bool {
        guard stage == "warning" || stage == "critical" else { return false }
        return await preparedModels.invalidate()
    }

    public func supportsWordTimestamps(modelFolder: URL) async throws -> Bool {
        try await whisperKit(for: modelFolder).kit.textDecoder.supportsWordTimestamps
    }

    public func isModelMultilingual(modelFolder: URL) async throws -> Bool {
        try await whisperKit(for: modelFolder).kit.textDecoder.isModelMultilingual
    }

    public func detectLanguage(
        audioURL: URL,
        modelFolder: URL
    ) async throws -> SpeechRuntimeLanguageDetection {
        let kit = try await whisperKit(for: modelFolder).kit
        let detection = try await kit.detectLanguage(audioPath: audioURL.path)
        return SpeechRuntimeLanguageDetection(
            languageCode: detection.language,
            probabilities: detection.langProbs
        )
    }

    public func promptTokens(
        from prompt: String?,
        modelFolder: URL
    ) async throws -> [Int]? {
        let kit = try await whisperKit(for: modelFolder).kit
        guard let tokenizer = kit.tokenizer,
              let prompt,
              !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        let tokens = tokenizer.encode(text: " " + prompt)
            .filter { $0 < tokenizer.specialTokens.specialTokenBegin }
        return tokens.isEmpty ? nil : tokens
    }

    public nonisolated static func decodingOptionAudit(
        _ options: SpeechRuntimeDecodingOptions
    ) -> SpeechRuntimeDecodingOptionAudit {
        let decodingOptions = makeDecodingOptions(options)
        return SpeechRuntimeDecodingOptionAudit(
            usePrefillPrompt: decodingOptions.usePrefillPrompt,
            promptTokenCount: decodingOptions.promptTokens?.count ?? 0,
            firstTokenLogProbabilityThreshold: decodingOptions.firstTokenLogProbThreshold,
            logProbabilityThreshold: decodingOptions.logProbThreshold,
            compressionRatioThreshold: decodingOptions.compressionRatioThreshold,
            noSpeechThreshold: decodingOptions.noSpeechThreshold,
            workerCount: decodingOptions.concurrentWorkerCount,
            withoutTimestamps: decodingOptions.withoutTimestamps,
            wordTimestamps: decodingOptions.wordTimestamps
        )
    }

    public func transcribe(
        audioURLs: [URL],
        modelFolder: URL,
        options: SpeechRuntimeDecodingOptions,
        onSegments: (@Sendable ([SpeechRuntimeDecodedSegment]) -> Void)? = nil
    ) async throws -> [Result<SpeechRuntimeDecodeResult, SpeechRuntimeDecoderFailure>] {
        let predecessor = transcribeTail
        let work = Task { () throws -> TranscribeOutput in
            _ = await predecessor?.result
            return try await self.performTranscribe(
                audioURLs: audioURLs,
                modelFolder: modelFolder,
                options: options,
                onSegments: onSegments
            )
        }
        transcribeTail = work
        defer {
            if transcribeTail == work { transcribeTail = nil }
        }
        return try await withTaskCancellationHandler {
            try await work.value
        } onCancel: {
            work.cancel()
        }
    }

    private func performTranscribe(
        audioURLs: [URL],
        modelFolder: URL,
        options: SpeechRuntimeDecodingOptions,
        onSegments: (@Sendable ([SpeechRuntimeDecodedSegment]) -> Void)?
    ) async throws -> [Result<SpeechRuntimeDecodeResult, SpeechRuntimeDecoderFailure>] {
        let kit = try await whisperKit(for: modelFolder).kit
        installTimestampRulesFilter(on: kit, options: options)
        let specialTokenBegin = kit.tokenizer?.specialTokens.specialTokenBegin
            ?? Self.defaultSpecialTokenBegin
        if let onSegments {
            kit.segmentDiscoveryCallback = { segments in
                onSegments(Self.decodedSegments(from: segments, specialTokenBegin: specialTokenBegin))
            }
        } else {
            kit.segmentDiscoveryCallback = nil
        }
        defer {
            kit.segmentDiscoveryCallback = nil
            kit.textDecoder.logitsFilters = []
        }

        let results = await kit.transcribeWithResults(
            audioPaths: audioURLs.map(\.path),
            decodeOptions: Self.makeDecodingOptions(options)
        )
        return results.map { result in
            switch result {
            case let .success(transcriptions):
                return .success(
                    SpeechRuntimeDecodeResult(
                        segments: Self.decodedSegments(
                            from: transcriptions.flatMap(\.segments),
                            specialTokenBegin: specialTokenBegin
                        ),
                        timings: Self.decodeTimings(from: transcriptions.last?.timings)
                    )
                )
            case let .failure(error):
                return .failure(.transcriptionFailed(String(describing: error)))
            }
        }
    }

    private func whisperKit(for modelFolder: URL) async throws -> (
        kit: WhisperKit, cacheHit: Bool, joinedInFlight: Bool
    ) {
        let path = modelFolder.standardizedFileURL.path
        let tokenizerFolder = self.tokenizerFolder
        let result = try await preparedModels.acquire(key: path) {
            Self.prepareTokenizerFolder(tokenizerFolder)
            func configuration(_ options: ModelComputeOptions) -> WhisperKitConfig {
                return WhisperKitConfig(
                    modelFolder: modelFolder.path,
                    tokenizerFolder: tokenizerFolder,
                    computeOptions: options,
                    verbose: false,
                    logLevel: .error,
                    prewarm: false,
                    load: true,
                    download: false,
                    useBackgroundDownloadSession: false
                )
            }
            var options = Self.computePolicy.modelComputeOptions
            do {
                return PreparedModel(kit: try await WhisperKit(configuration(options)))
            } catch {
                try Task.checkCancellation()
                guard WhisperEncoderRecovery.shouldRetry(modelFolder, error: error) else { throw error }
                options.audioEncoderCompute = .cpuOnly
                return PreparedModel(kit: try await WhisperKit(configuration(options)))
            }
        }
        return (result.resource.kit, result.cacheHit, result.joinedInFlight)
    }

    /// Rebuildable Hub cache: exists before WhisperKit writes and never backs up.
    private static func prepareTokenizerFolder(_ folder: URL) {
        var folder = folder
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? folder.setResourceValues(values)
    }

    private func installTimestampRulesFilter(
        on kit: WhisperKit,
        options: SpeechRuntimeDecodingOptions
    ) {
        guard let sampleBegin = options.timestampRulesSampleBegin,
              let tokenizer = kit.tokenizer else {
            kit.textDecoder.logitsFilters = []
            return
        }
        kit.textDecoder.logitsFilters = [
            TimestampRulesFilter(
                specialTokens: tokenizer.specialTokens,
                sampleBegin: sampleBegin,
                maxInitialTimestampIndex: nil,
                isModelMultilingual: false
            )
        ]
    }

    private nonisolated static func makeDecodingOptions(
        _ options: SpeechRuntimeDecodingOptions
    ) -> DecodingOptions {
        DecodingOptions(
            task: .transcribe,
            language: options.languageCode,
            usePrefillPrompt: true,
            detectLanguage: options.languageCode == nil,
            skipSpecialTokens: true,
            withoutTimestamps: false,
            wordTimestamps: options.wordTimestamps,
            promptTokens: options.promptTokens,
            firstTokenLogProbThreshold: options.firstTokenLogProbabilityThreshold,
            concurrentWorkerCount: options.workerCount
        )
    }

    private nonisolated static func decodedSegments(
        from segments: [TranscriptionSegment],
        specialTokenBegin: Int
    ) -> [SpeechRuntimeDecodedSegment] {
        segments.map { segment in
            SpeechRuntimeDecodedSegment(
                start: TimeInterval(segment.start),
                end: TimeInterval(segment.end),
                text: segment.text,
                averageLogProbability: Double(segment.avgLogprob),
                noSpeechProbability: Double(segment.noSpeechProb),
                wordTimings: (segment.words ?? []).map { word in
                    SpeechRuntimeWordTiming(
                        text: word.word,
                        tokenIDs: word.tokens,
                        start: TimeInterval(word.start),
                        end: TimeInterval(word.end),
                        probability: Double(word.probability)
                    )
                },
                wordTokenCount: segment.tokens.filter { $0 < specialTokenBegin }.count
            )
        }
    }

    private nonisolated static func decodeTimings(
        from timings: TranscriptionTimings?
    ) -> SpeechRuntimeDecodeTimings? {
        guard let timings else { return nil }
        return SpeechRuntimeDecodeTimings(
            audioLoadingElapsed: timings.audioLoading,
            logmelElapsed: timings.logmels,
            encodingElapsed: timings.encoding,
            decodingLoopElapsed: timings.decodingLoop,
            decodingWindowingElapsed: timings.decodingWindowing,
            wordTimestampsElapsed: timings.decodingWordTimestamps,
            fullPipelineElapsed: timings.fullPipeline,
            realTimeFactor: timings.realTimeFactor,
            encodingRunCount: decodeCounter(timings.totalEncodingRuns),
            decodingLoopCount: decodeCounter(timings.totalDecodingLoops),
            decodingFallbackCount: decodeCounter(timings.totalDecodingFallbacks),
            timestampAlignmentRunCount: decodeCounter(timings.totalTimestampAlignmentRuns),
            inputAudioSeconds: timings.inputAudioSeconds
        )
    }

    private nonisolated static func decodeCounter(_ value: Double?) -> Int? {
        guard let value, value.isFinite, value >= 0 else { return nil }
        return Int(value)
    }
}
