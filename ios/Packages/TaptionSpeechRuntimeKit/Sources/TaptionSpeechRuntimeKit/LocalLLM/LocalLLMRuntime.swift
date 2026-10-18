import Foundation
import MLXHuggingFace
import MLXLLM
import MLXLMCommon
import Tokenizers

public actor LocalLLMRuntime {
    public enum RuntimeError: Error, Equatable, Sendable {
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
        case invalidAdapterArtifact
        case unsupportedToolCall
        case cancelled
    }

    public struct State: Equatable, Sendable {
        public let modelID: AIModelID?
        public let revision: String?
        public let rootURL: URL?
        public let isLoaded: Bool
    }

    public static var defaultRootURL: URL {
        AIModelInstaller.baseURL()
    }

    private var modelContainer: ModelContainer?
    private var loadedModelID: AIModelID?
    private var loadedRootURL: URL?
    private var loadingModelID: AIModelID?
    private var isGenerating = false
    private var lifecycleToken: UInt = 0

    public init() {}

    public var state: State {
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

    @discardableResult
    public func load(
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

    public func unload() {
        lifecycleToken &+= 1
        modelContainer = nil
        loadedModelID = nil
        loadedRootURL = nil
    }

    public func generate(
        prompt: String,
        modelID: AIModelID,
        rootURL: URL? = nil,
        maxTokens: Int,
        adapterDirectory: URL? = nil,
        onProgress: (@Sendable (Double) -> Void)? = nil
    ) async throws -> String {
        try checkCancellation()
        guard !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw RuntimeError.invalidModelOutput
        }
        guard let descriptor = AIModelCatalogStore.descriptor(for: modelID) else {
            throw RuntimeError.unknownModel
        }
        try enforceResourcePolicy(for: descriptor)
        _ = try await load(modelID: modelID, rootURL: rootURL, onProgress: onProgress)
        guard let modelContainer else { throw RuntimeError.modelNotInstalled }
        guard !isGenerating else { throw RuntimeError.loadInProgress }
        isGenerating = true
        defer { isGenerating = false }
        let token = lifecycleToken

        if let adapterDirectory {
            return try await generateWithAdapter(
                prompt: prompt,
                adapterDirectory: adapterDirectory,
                modelContainer: modelContainer,
                token: token,
                maxTokens: maxTokens
            )
        }

        let input = UserInput(
            prompt: prompt,
            additionalContext: ["enable_thinking": false]
        )
        let languageModelInput = try await modelContainer.prepare(input: input)
        try checkCancellation()
        guard lifecycleToken == token else { throw RuntimeError.cancelled }

        let parameters = GenerateParameters(
            maxTokens: max(1, maxTokens),
            temperature: 0,
            topP: 1,
            topK: 0,
            prefillStepSize: 256,
            seed: 0
        )
        let stream = try await modelContainer.generate(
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
        guard !output.isEmpty else { throw RuntimeError.invalidModelOutput }
        return output
    }

    private func generateWithAdapter(
        prompt: String,
        adapterDirectory: URL,
        modelContainer: ModelContainer,
        token: UInt,
        maxTokens: Int
    ) async throws -> String {
        let parameters = GenerateParameters(
            maxTokens: max(1, maxTokens),
            temperature: 0,
            topP: 1,
            topK: 0,
            prefillStepSize: 256,
            seed: 0
        )
        let output: String
        do {
            output = try await modelContainer.perform { context in
                let adapter = try LoRAContainer.from(directory: adapterDirectory)
                defer { context.model.unload(adapter: adapter) }
                try context.model.load(adapter: adapter)

                let input = try await context.processor.prepare(
                    input: UserInput(
                        prompt: prompt,
                        additionalContext: ["enable_thinking": false]
                    )
                )
                let stream = try MLXLMCommon.generate(
                    input: input,
                    parameters: parameters,
                    context: context
                )
                var generated = ""
                for await generation in stream {
                    guard !Task.isCancelled else { throw RuntimeError.cancelled }
                    if case .chunk(let chunk) = generation {
                        generated.append(chunk)
                    }
                }
                return generated
            }
        } catch let error as RuntimeError {
            throw error
        } catch {
            throw RuntimeError.invalidAdapterArtifact
        }
        try checkCancellation()
        guard lifecycleToken == token else { throw RuntimeError.cancelled }
        guard !output.isEmpty else { throw RuntimeError.invalidModelOutput }
        return output
    }

    private func enforceResourcePolicy(for descriptor: AIModelDescriptor) throws {
        let thermalState = ProcessInfo.processInfo.thermalState
        // THM018 heat ladder: a new local-LLM load is refused only at `.critical`.
        guard thermalState != .critical else {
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
            throw LocalLLMRuntime.RuntimeError.revisionMismatch
        }
        guard manifest.manifestDigestIsIntact, manifest.entriesAreWellFormed else {
            throw LocalLLMRuntime.RuntimeError.manifestInvalid
        }
        let result = AIModelArtifactVerifier.verify(
            manifest: manifest,
            installedAt: directory
        )
        guard result == .verified else {
            throw LocalLLMRuntime.RuntimeError.artifactVerificationFailed(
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
