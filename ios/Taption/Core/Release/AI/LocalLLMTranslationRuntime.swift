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

        // REL1116ALL: one prompt for the whole document overflowed the context
        // and the token budget on long projects (36-character UUIDs per cue).
        // Translate bounded batches and refer to cues by batch-local index.
        let segments = request.sourceSegments
        var cues: [SubtitleTranslationProposalCue] = []
        cues.reserveCapacity(segments.count)
        var batchStart = 0
        while batchStart < segments.count {
            try Task.checkCancellation()
            let batchEnd = min(batchStart + Self.batchCueCount, segments.count)
            let batch = Array(segments[batchStart..<batchEnd])
            let prompt = try Self.makePrompt(for: batch, request: request)
            let output = try await runtime.generate(
                prompt: prompt,
                modelID: modelID,
                rootURL: rootURL,
                maxTokens: max(512, batch.count * 64 + 128),
                // Load progress is only meaningful for the first batch.
                onProgress: batchStart == 0 ? onProgress : nil
            )
            cues.append(contentsOf: try Self.makeCues(from: output, batch: batch))
            batchStart = batchEnd
        }
        try Task.checkCancellation()
        return try makeProposal(cues: cues, request: request)
    }

    nonisolated static let batchCueCount = 30

    nonisolated static func makePrompt(
        for batch: [SubtitleSegment],
        request: SubtitleTranslationRequest
    ) throws -> String {
        let source = batch.enumerated().map {
            StableSourceCue(index: $0.offset + 1, sourceText: $0.element.text)
        }
        let encoder = TaptionJSONFileStore.makeEncoder(.compactSorted)
        let data = try encoder.encode(source)
        guard let sourceJSON = String(data: data, encoding: .utf8) else {
            throw RuntimeError.invalidModelOutput
        }
        return """
        Translate each subtitle cue from \(request.sourceLanguage.languageTag) to \(request.targetLanguageTag). Preserve cue order and return no timing, metadata, or commentary. Return exactly one JSON object with this shape and nothing else: {"cues":[{"index":1,"translatedText":"text"}]}. Return every index exactly once and keep it unchanged. Output style: \(request.outputStyle.rawValue).
        source_cues=\(sourceJSON)
        """
    }

    /// Maps one batch's index-keyed output back to the batch's cue IDs. Every
    /// index must appear exactly once with non-empty text.
    nonisolated static func makeCues(
        from output: String,
        batch: [SubtitleSegment]
    ) throws -> [SubtitleTranslationProposalCue] {
        guard let data = output.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(StableModelOutput.self, from: data),
              decoded.cues.count == batch.count else {
            throw RuntimeError.invalidModelOutput
        }
        var textByIndex: [Int: String] = [:]
        for cue in decoded.cues {
            guard (1...batch.count).contains(cue.index),
                  textByIndex.updateValue(cue.translatedText, forKey: cue.index) == nil,
                  !cue.translatedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw RuntimeError.invalidModelOutput
            }
        }
        return batch.enumerated().compactMap { offset, segment in
            textByIndex[offset + 1].map {
                SubtitleTranslationProposalCue(cueID: segment.id, translatedText: $0)
            }
        }
    }

    private func makeProposal(
        cues: [SubtitleTranslationProposalCue],
        request: SubtitleTranslationRequest
    ) throws -> SubtitleTranslationProposal {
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
        guard (try? SubtitleTranslationProposalValidator.validate(
            request: request,
            proposal: proposal
        )) != nil else {
            throw RuntimeError.invalidModelOutput
        }
        return proposal
    }
}

nonisolated private struct StableSourceCue: Codable, Sendable {
    let index: Int
    let sourceText: String
}

nonisolated private struct StableModelOutput: Decodable, Sendable {
    let cues: [StableModelOutputCue]
}

nonisolated private struct StableModelOutputCue: Decodable, Sendable {
    let index: Int
    let translatedText: String
}
