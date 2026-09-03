import Foundation
import MLXHuggingFace
import MLXLLM
import MLXLMCommon
import Tokenizers

/// Actor-isolated inference runtime for the approved, locally-installed MLX
/// translation models. Download and publication are owned by
/// `AIModelInstaller`; this runtime only loads a verified snapshot and emits a
/// validated translation proposal.
actor LocalLLMTranslationRuntime {
    enum RuntimeError: Error, Equatable, Sendable {
        case unknownModel
        case modelNotInstalled
        case manifestInvalid
        case artifactVerificationFailed(String)
        case revisionMismatch
        case loadInProgress
        case unsupportedThermalState
        case insufficientPhysicalMemory(required: UInt64, actual: UInt64)
        case emptySourceSnapshot
        case invalidModelOutput
        case unsupportedToolCall
        case cancelled
    }

    struct State: Equatable, Sendable {
        let modelID: AIModelID?
        let revision: String?
        let rootURL: URL?
        let isLoaded: Bool

        fileprivate init(
            modelID: AIModelID?,
            revision: String?,
            rootURL: URL?,
            isLoaded: Bool
        ) {
            self.modelID = modelID
            self.revision = revision
            self.rootURL = rootURL
            self.isLoaded = isLoaded
        }
    }

    static var defaultRootURL: URL {
        AIModelInstaller.baseURL()
    }

    private var modelContainer: ModelContainer?
    private var loadedModelID: AIModelID?
    private var loadedRootURL: URL?
    private var loadingModelID: AIModelID?
    private var lifecycleToken: UInt = 0

    init() {}

    var state: State {
        guard let loadedModelID,
              let descriptor = AIModelCatalogStore.descriptor(for: loadedModelID) else {
            return State(modelID: nil, revision: nil, rootURL: nil, isLoaded: false)
        }
        return State(
            modelID: loadedModelID,
            revision: descriptor.revision,
            rootURL: loadedRootURL,
            isLoaded: modelContainer != nil
        )
    }

    /// Loads a verified model snapshot. The exact catalog revision is used as
    /// the `ModelConfiguration` revision and `useLatest` is always disabled.
    @discardableResult
    func load(
        modelID: AIModelID,
        rootURL: URL? = nil,
        onProgress: (@Sendable (Double) -> Void)? = nil
    ) async throws -> State {
        try checkCancellation()
        guard let descriptor = AIModelCatalogStore.descriptor(for: modelID),
              let manifest = AIModelCatalogStore.manifest(for: modelID),
              descriptor.hasPinnedArtifactManifest,
              manifest.manifestDigest == descriptor.checksum else {
            throw RuntimeError.unknownModel
        }
        try enforceResourcePolicy(for: descriptor)

        let installRoot = rootURL ?? Self.defaultRootURL
        if loadedModelID == modelID,
           loadedRootURL == installRoot,
           modelContainer != nil {
            return state
        }
        guard loadingModelID == nil else { throw RuntimeError.loadInProgress }

        let installURL = AIModelInstaller.installDirectoryURL(
            for: modelID,
            rootURL: installRoot
        )
        guard AIModelInstaller.installState(
            for: modelID,
            manifest: manifest,
            rootURL: installRoot
        ) == .installed else {
            throw RuntimeError.modelNotInstalled
        }

        loadingModelID = modelID
        let token = lifecycleToken
        defer { loadingModelID = nil }

        if loadedModelID != modelID || loadedRootURL != installRoot {
            modelContainer = nil
            loadedModelID = nil
            loadedRootURL = nil
        }

        do {
            let configuration = ModelConfiguration(
                id: descriptor.modelRepository,
                revision: descriptor.revision,
                extraEOSTokens: ["<|im_end|>", "<|endoftext|>"],
                stopStrings: ["<|im_end|>", "<|endoftext|>"]
            )
            let downloader = InstalledModelDownloader(
                directory: installURL,
                repository: descriptor.modelRepository,
                revision: descriptor.revision,
                manifest: manifest
            )
            let container = try await loadModelContainer(
                from: downloader,
                using: #huggingFaceTokenizerLoader(),
                configuration: configuration,
                useLatest: false,
                progressHandler: { progress in
                    onProgress?(progress.fractionCompleted)
                }
            )
            try checkCancellation()
            guard lifecycleToken == token else { throw RuntimeError.cancelled }
            modelContainer = container
            loadedModelID = modelID
            loadedRootURL = installRoot
            onProgress?(1)
            return state
        } catch is CancellationError {
            throw RuntimeError.cancelled
        }
    }

    /// Releases the model and invalidates any in-flight load or generation.
    func unload() {
        lifecycleToken &+= 1
        modelContainer = nil
        loadedModelID = nil
        loadedRootURL = nil
    }

    /// Generates a stable cue-only JSON response and validates it against the
    /// request snapshot before returning it to the translation coordinator.
    func translate(
        request: SubtitleTranslationRequest,
        modelID: AIModelID,
        rootURL: URL? = nil,
        onProgress: (@Sendable (Double) -> Void)? = nil
    ) async throws -> SubtitleTranslationProposal {
        try checkCancellation()
        guard !request.sourceSegments.isEmpty else { throw RuntimeError.emptySourceSnapshot }
        guard let descriptor = AIModelCatalogStore.descriptor(for: modelID) else {
            throw RuntimeError.unknownModel
        }
        try enforceResourcePolicy(for: descriptor)

        _ = try await load(modelID: modelID, rootURL: rootURL, onProgress: onProgress)
        guard let container = modelContainer else { throw RuntimeError.modelNotInstalled }
        let token = lifecycleToken

        let prompt = try makePrompt(for: request)
        let input = UserInput(
            prompt: prompt,
            additionalContext: ["enable_thinking": false]
        )
        let languageModelInput = try await container.prepare(input: input)
        try checkCancellation()
        guard lifecycleToken == token else { throw RuntimeError.cancelled }

        let maxTokens = max(512, request.sourceSegments.count * 64 + 128)
        let parameters = GenerateParameters(
            maxTokens: maxTokens,
            temperature: 0,
            topP: 1,
            topK: 0,
            prefillStepSize: 256,
            seed: 0
        )
        let stream = try await container.generate(
            input: languageModelInput,
            parameters: parameters
        )

        var output = ""
        for await generation in stream {
            try checkCancellation()
            guard lifecycleToken == token else { throw RuntimeError.cancelled }
            if case .chunk(let chunk) = generation {
                output.append(chunk)
            }
        }
        try checkCancellation()
        guard lifecycleToken == token else { throw RuntimeError.cancelled }
        return try makeProposal(from: output, request: request)
    }

    private func makePrompt(for request: SubtitleTranslationRequest) throws -> String {
        let source = request.sourceSegments.map {
            StableSourceCue(cueID: $0.id.uuidString, sourceText: $0.text)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(source)
        guard let sourceJSON = String(data: data, encoding: .utf8) else {
            throw RuntimeError.invalidModelOutput
        }
        return """
        Translate each subtitle cue from \(request.sourceLanguage.languageTag) to \(request.targetLanguageTag). Preserve cue order and return no timing, metadata, or commentary. Return exactly one JSON object with this shape and nothing else: {"cues":[{"cueID":"UUID","translatedText":"text"}]}. Keep every cueID unchanged. Output style: \(request.outputStyle.rawValue).
        source_cues=\(sourceJSON)
        """
    }

    private func makeProposal(
        from output: String,
        request: SubtitleTranslationRequest
    ) throws -> SubtitleTranslationProposal {
        guard let data = output.data(using: .utf8) else {
            throw RuntimeError.invalidModelOutput
        }
        let decoded: StableModelOutput
        do {
            decoded = try JSONDecoder().decode(StableModelOutput.self, from: data)
        } catch {
            throw RuntimeError.invalidModelOutput
        }
        let cues = decoded.cues.map {
            SubtitleTranslationProposalCue(
                cueID: $0.cueID,
                translatedText: $0.translatedText
            )
        }
        let proposal = SubtitleTranslationProposal(
            requestID: request.requestID,
            generationID: request.generationID,
            sourceRevision: request.sourceRevision,
            sourceLanguage: request.sourceLanguage,
            targetLanguageTag: request.targetLanguageTag,
            providerID: request.providerID,
            outputStyle: request.outputStyle,
            sourceSegments: request.sourceSegments,
            cues: cues
        )
        do {
            try SubtitleTranslationProposalValidator.validate(
                request: request,
                proposal: proposal
            )
        } catch {
            throw RuntimeError.invalidModelOutput
        }
        return proposal
    }

    private func enforceResourcePolicy(for descriptor: AIModelDescriptor) throws {
        let thermalState = ProcessInfo.processInfo.thermalState
        guard thermalState != .serious, thermalState != .critical else {
            throw RuntimeError.unsupportedThermalState
        }

        let requiredPhysicalMemory: UInt64 = descriptor.id == .qwen3_4b_4bit
            ? 8 * 1024 * 1024 * 1024
            : 4 * 1024 * 1024 * 1024
        let physicalMemory = ProcessInfo.processInfo.physicalMemory
        guard physicalMemory >= requiredPhysicalMemory else {
            throw RuntimeError.insufficientPhysicalMemory(
                required: requiredPhysicalMemory,
                actual: physicalMemory
            )
        }
    }

    private func checkCancellation() throws {
        guard !Task.isCancelled else { throw RuntimeError.cancelled }
    }
}

private struct StableSourceCue: Codable, Sendable {
    let cueID: String
    let sourceText: String
}

private struct StableModelOutput: Decodable, Sendable {
    let cues: [StableModelOutputCue]
}

private struct StableModelOutputCue: Decodable, Sendable {
    let cueID: UUID
    let translatedText: String
}

private struct InstalledModelDownloader: Downloader, Sendable {
    let directory: URL
    let repository: String
    let revision: String
    let manifest: AIModelArtifactManifest

    func download(
        id: String,
        revision requestedRevision: String?,
        matching _: [String],
        useLatest _: Bool,
        progressHandler: @Sendable @escaping (Progress) -> Void
    ) async throws -> URL {
        try Task.checkCancellation()
        guard id == repository, requestedRevision == revision else {
            throw LocalLLMTranslationRuntime.RuntimeError.revisionMismatch
        }
        guard manifest.manifestDigestIsIntact, manifest.entriesAreWellFormed else {
            throw LocalLLMTranslationRuntime.RuntimeError.manifestInvalid
        }
        let result = AIModelArtifactVerifier.verify(
            manifest: manifest,
            installedAt: directory
        )
        guard result == .verified else {
            throw LocalLLMTranslationRuntime.RuntimeError.artifactVerificationFailed(
                String(describing: result)
            )
        }
        let progress = Progress(totalUnitCount: 1)
        progress.completedUnitCount = 1
        progressHandler(progress)
        try Task.checkCancellation()
        return directory
    }
}
