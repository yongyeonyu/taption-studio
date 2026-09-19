import Foundation
import TaptionFileSupportKit
import TaptionSpeechRuntimeKit

nonisolated enum LocalLLMRuntimePool {
    static let shared = LocalLLMRuntime()
}

/// App-level translation adapter around the package-owned MLX runtime.
///
/// The package owns model installation, verification, load/unload, resource
/// policy and token generation. This adapter owns only the subtitle-specific
/// prompt and validated proposal conversion.
actor LocalLLMTranslationRuntime {
    typealias RuntimeError = LocalLLMRuntime.RuntimeError
    typealias State = LocalLLMRuntime.State

    static var defaultRootURL: URL {
        LocalLLMRuntime.defaultRootURL
    }

    private let runtime: LocalLLMRuntime

    init(runtime: LocalLLMRuntime = LocalLLMRuntimePool.shared) {
        self.runtime = runtime
    }

    var state: State {
        get async { await runtime.state }
    }

    @discardableResult
    func load(
        modelID: AIModelID,
        rootURL: URL? = nil,
        onProgress: (@Sendable (Double) -> Void)? = nil
    ) async throws -> State {
        try await runtime.load(
            modelID: modelID,
            rootURL: rootURL,
            onProgress: onProgress
        )
    }

    func unload() async {
        await runtime.unload()
    }

    func translate(
        request: SubtitleTranslationRequest,
        modelID: AIModelID,
        rootURL: URL? = nil,
        onProgress: (@Sendable (Double) -> Void)? = nil
    ) async throws -> SubtitleTranslationProposal {
        try Task.checkCancellation()
        guard !request.sourceSegments.isEmpty else {
            throw RuntimeError.emptySourceSnapshot
        }

        let prompt = try makePrompt(for: request)
        let output = try await runtime.generate(
            prompt: prompt,
            modelID: modelID,
            rootURL: rootURL,
            maxTokens: max(512, request.sourceSegments.count * 64 + 128),
            onProgress: onProgress
        )
        return try makeProposal(from: output, request: request)
    }

    private func makePrompt(for request: SubtitleTranslationRequest) throws -> String {
        let source = request.sourceSegments.map {
            StableSourceCue(cueID: $0.id.uuidString, sourceText: $0.text)
        }
        let encoder = TaptionJSONFileStore.makeEncoder(.compactSorted)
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
        guard let data = output.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(StableModelOutput.self, from: data) else {
            throw RuntimeError.invalidModelOutput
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
            cues: decoded.cues.map {
                SubtitleTranslationProposalCue(
                    cueID: $0.cueID,
                    translatedText: $0.translatedText
                )
            }
        )
        guard (try? SubtitleTranslationProposalValidator.validate(
            request: request,
            proposal: proposal
        )) != nil else {
            throw RuntimeError.invalidModelOutput
        }
        return proposal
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
