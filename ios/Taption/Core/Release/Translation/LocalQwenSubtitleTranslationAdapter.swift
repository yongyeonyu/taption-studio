import Foundation
import TaptionSpeechRuntimeKit

/// The UI-free seam used by local subtitle translation adapters.
///
/// The concrete MLX runtime owns model loading and generation. Keeping that
/// actor behind this protocol makes proposal validation and lifecycle state
/// testable without installing a model or coupling a coordinator to MLX.
protocol LocalSubtitleTranslationRuntimeProtocol: Sendable {
    func translate(
        request: SubtitleTranslationRequest,
        modelID: AIModelID,
        rootURL: URL?,
        onProgress: (@Sendable (Double) -> Void)?
    ) async throws -> SubtitleTranslationProposal

    func unload() async
}

extension LocalLLMTranslationRuntime: LocalSubtitleTranslationRuntimeProtocol {}

/// Provenance for a local translation attempt. It intentionally contains no
/// subtitle text; source content remains in the immutable proposal only.
nonisolated struct LocalSubtitleTranslationProvenance: Codable, Equatable, Sendable {
    let modelID: AIModelID
    let modelRevision: String
    let requestID: String
    let generationID: String
    let sourceRevision: Int
    let sourceLanguageTag: String
    let targetLanguageTag: String
    let providerID: SubtitleTranslationProviderID
    let sourceCueIDs: [UUID]

    var sourceCueCount: Int { sourceCueIDs.count }
}

nonisolated enum LocalQwenSubtitleTranslationAdapterError: Error, Equatable, Sendable {
    case invalidRequest
    case modelUnavailable
    case busy
    case cancelled
    case staleResult
    case invalidProposal
    case runtimeFailure
}

nonisolated enum LocalQwenSubtitleTranslationAdapterState: Equatable, Sendable {
    case idle
    case translating(LocalSubtitleTranslationProvenance)
    case completed(LocalSubtitleTranslationProvenance)
    case cancelled(LocalSubtitleTranslationProvenance)
    case failed(
        provenance: LocalSubtitleTranslationProvenance?,
        error: LocalQwenSubtitleTranslationAdapterError
    )
}

/// Actor-isolated Qwen adapter for the existing local MLX runtime.
///
/// It never mutates canonical subtitles. Every result is checked against the
/// exact request snapshot before it is returned, and cancellation invalidates
/// the run token so a late runtime response cannot be published.
actor LocalQwenSubtitleTranslationAdapter<Runtime: LocalSubtitleTranslationRuntimeProtocol> {
    typealias ProgressHandler = @Sendable (Double) -> Void

    private let runtime: Runtime
    private let modelID: AIModelID
    private let rootURL: URL?
    private var activeRunToken: UUID?
    private(set) var state: LocalQwenSubtitleTranslationAdapterState = .idle

    init(
        runtime: Runtime,
        modelID: AIModelID = .recommended,
        rootURL: URL? = nil
    ) {
        self.runtime = runtime
        self.modelID = modelID
        self.rootURL = rootURL
    }

    /// Construct the shipping adapter around the approved MLX runtime.
    init(
        modelID: AIModelID = .recommended,
        rootURL: URL? = nil
    ) where Runtime == LocalLLMTranslationRuntime {
        self.init(
            runtime: LocalLLMTranslationRuntime(),
            modelID: modelID,
            rootURL: rootURL
        )
    }

    func translate(
        request: SubtitleTranslationRequest,
        onProgress: ProgressHandler? = nil
    ) async throws -> SubtitleTranslationProposal {
        guard activeRunToken == nil else {
            throw LocalQwenSubtitleTranslationAdapterError.busy
        }

        let provenance: LocalSubtitleTranslationProvenance
        do {
            provenance = try makeProvenance(for: request)
        } catch let error as LocalQwenSubtitleTranslationAdapterError {
            state = .failed(provenance: nil, error: error)
            throw error
        }
        let runToken = UUID()
        activeRunToken = runToken
        state = .translating(provenance)

        do {
            let proposal = try await runtime.translate(
                request: request,
                modelID: modelID,
                rootURL: rootURL,
                onProgress: { value in
                    onProgress?(min(1, max(0, value)))
                }
            )
            try Task.checkCancellation()
            guard activeRunToken == runToken else {
                switch state {
                case .cancelled:
                    throw LocalQwenSubtitleTranslationAdapterError.cancelled
                default:
                    throw LocalQwenSubtitleTranslationAdapterError.staleResult
                }
            }

            do {
                try SubtitleTranslationProposalValidator.validate(
                    request: request,
                    proposal: proposal
                )
            } catch {
                throw LocalQwenSubtitleTranslationAdapterError.invalidProposal
            }

            activeRunToken = nil
            state = .completed(provenance)
            onProgress?(1)
            return proposal
        } catch let error as LocalQwenSubtitleTranslationAdapterError {
            finish(
                runToken: runToken,
                provenance: provenance,
                error: error
            )
            throw error
        } catch is CancellationError {
            let error = LocalQwenSubtitleTranslationAdapterError.cancelled
            finish(
                runToken: runToken,
                provenance: provenance,
                error: error
            )
            throw error
        } catch let error as LocalLLMTranslationRuntime.RuntimeError {
            let mapped = Self.mapRuntimeError(error)
            finish(
                runToken: runToken,
                provenance: provenance,
                error: mapped
            )
            throw mapped
        } catch {
            let mapped = LocalQwenSubtitleTranslationAdapterError.runtimeFailure
            finish(
                runToken: runToken,
                provenance: provenance,
                error: mapped
            )
            throw mapped
        }
    }

    /// Cancels the active run and invalidates any late proposal.
    func cancel() async {
        guard activeRunToken != nil else { return }
        activeRunToken = nil
        switch state {
        case .translating(let provenance):
            state = .cancelled(provenance)
        case .idle, .completed, .cancelled, .failed:
            break
        }
        await runtime.unload()
    }

    private func makeProvenance(
        for request: SubtitleTranslationRequest
    ) throws -> LocalSubtitleTranslationProvenance {
        guard let descriptor = AIModelCatalogStore.descriptor(for: modelID),
              descriptor.modelRepository.localizedCaseInsensitiveContains("qwen"),
              !descriptor.revision.isEmpty else {
            throw LocalQwenSubtitleTranslationAdapterError.modelUnavailable
        }

        let source = request.sourceSegments
        guard !request.requestID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !request.generationID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !request.sourceLanguage.languageTag.isEmpty,
              !request.targetLanguageTag.isEmpty,
              request.sourceLanguage.languageTag.caseInsensitiveCompare(
                  request.targetLanguageTag
              ) != .orderedSame,
              !source.isEmpty,
              source == SubtitleTranslationRequest.canonicalSourceSnapshot(
                  from: source
              ) else {
            throw LocalQwenSubtitleTranslationAdapterError.invalidRequest
        }

        let cueIDs = source.map(\.id)
        guard Set(cueIDs).count == cueIDs.count else {
            throw LocalQwenSubtitleTranslationAdapterError.invalidRequest
        }

        return LocalSubtitleTranslationProvenance(
            modelID: modelID,
            modelRevision: descriptor.revision,
            requestID: request.requestID,
            generationID: request.generationID,
            sourceRevision: request.sourceRevision,
            sourceLanguageTag: request.sourceLanguage.languageTag,
            targetLanguageTag: request.targetLanguageTag,
            providerID: request.providerID,
            sourceCueIDs: cueIDs
        )
    }

    private func finish(
        runToken: UUID,
        provenance: LocalSubtitleTranslationProvenance,
        error: LocalQwenSubtitleTranslationAdapterError
    ) {
        guard activeRunToken == runToken else { return }
        activeRunToken = nil
        state = error == .cancelled
            ? .cancelled(provenance)
            : .failed(provenance: provenance, error: error)
    }

    private static func mapRuntimeError(
        _ error: LocalLLMTranslationRuntime.RuntimeError
    ) -> LocalQwenSubtitleTranslationAdapterError {
        switch error {
        case .cancelled:
            return .cancelled
        case .unknownModel, .modelNotInstalled, .manifestInvalid,
             .artifactVerificationFailed, .revisionMismatch:
            return .modelUnavailable
        case .invalidModelOutput:
            return .invalidProposal
        case .loadInProgress:
            return .busy
        case .unsupportedThermalState, .insufficientPhysicalMemory,
             .invalidAdapterArtifact,
             .emptySourceSnapshot, .unsupportedToolCall:
            return .runtimeFailure
        }
    }
}
