import Foundation
import TaptionSpeechRuntimeKit
import TaptionSubtitleLearningKit

nonisolated enum SubtitleLearningArtifactProposalRuntimeError: Error, Equatable, Sendable {
    case invalidArtifact
    case incompatibleModel
    case modelUnavailable
    case invalidModelOutput
}

protocol SubtitleLearningLocalLLMGenerating: Sendable {
    func generate(
        prompt: String,
        modelID: AIModelID,
        rootURL: URL?,
        maxTokens: Int,
        adapterDirectory: URL?,
        onProgress: (@Sendable (Double) -> Void)?
    ) async throws -> String
}

extension LocalLLMRuntime: SubtitleLearningLocalLLMGenerating {}

/// Resolves language-scoped artifacts and produces immutable proposals. It
/// never receives a mutable editor model and never changes canonical captions.
actor SubtitleLearningArtifactProposalRuntime: SubtitleLearningProposalRuntimeProtocol {
    private static let boundaryFeatureNames: Set<String> = [
        "vad_gap_seconds",
        "left_duration_seconds",
        "right_duration_seconds",
        "left_character_count",
        "right_character_count",
        "left_characters_per_second",
        "right_characters_per_second",
        "left_ends_question",
        "left_ends_exclamation",
        "right_starts_dialogue_marker"
    ]

    private let artifactStore: SubtitleLearningArtifactStore
    private let llmRuntime: any SubtitleLearningLocalLLMGenerating
    private let modelRootURL: URL?
    private let temporaryDirectory: URL

    init(
        rootURL: URL,
        llmRuntime: any SubtitleLearningLocalLLMGenerating = LocalLLMRuntimePool.shared,
        modelRootURL: URL? = nil,
        temporaryDirectory: URL = FileManager.default.temporaryDirectory
    ) {
        artifactStore = SubtitleLearningArtifactStore(rootURL: rootURL)
        self.llmRuntime = llmRuntime
        self.modelRootURL = modelRootURL
        self.temporaryDirectory = temporaryDirectory
    }

    func makeProposals(
        captions: [SubtitleSegment],
        sourceRevision: Int,
        sourceFPS: Double,
        languageTag: String?,
        generation: UInt64,
        onProgress: (@Sendable (Double) -> Void)? = nil
    ) async throws -> SubtitleLearningProposalRuntimeResult {
        try Task.checkCancellation()
        let language = SubtitleLearningRuntime.languageKey(for: languageTag)
        guard CustomSubtitlePolicyLanguageKey.normalized(language) == language else {
            return SubtitleLearningProposalRuntimeResult(
                proposals: [],
                activeArtifactCount: 0
            )
        }
        let snapshot = SubtitleLearningReviewedProposalBatch.snapshot(
            captions: captions,
            generation: generation,
            sourceRevision: sourceRevision,
            sourceFPS: sourceFPS
        )
        guard !snapshot.cues.isEmpty else {
            return SubtitleLearningProposalRuntimeResult(
                proposals: [],
                activeArtifactCount: 0
            )
        }

        let boundaryArtifact = artifactStore.activeArtifact(
            for: language,
            kind: .boundaryTimingModel
        )
        let llmArtifact = artifactStore.activeArtifact(for: language, kind: .llmAdapter)
        let activeArtifactCount = [boundaryArtifact, llmArtifact].compactMap { $0 }.count
        var proposals: [SubtitleLearningProposal] = []

        if let boundaryArtifact {
            let proposal = try makeBoundaryProposal(
                artifact: boundaryArtifact,
                snapshot: snapshot,
                sourceFPS: sourceFPS,
                language: language
            )
            if let proposal { proposals.append(proposal) }
        }
        onProgress?(llmArtifact == nil ? 1 : 0.1)
        try Task.checkCancellation()

        if let llmArtifact,
           let proposal = try await makeLLMProposal(
            artifact: llmArtifact,
            snapshot: snapshot,
            language: language,
            onProgress: onProgress
           ) {
            proposals.append(proposal)
        }
        onProgress?(1)
        return SubtitleLearningProposalRuntimeResult(
            proposals: proposals,
            activeArtifactCount: activeArtifactCount
        )
    }

    private func makeBoundaryProposal(
        artifact: SubtitleLearningArtifactDescriptor,
        snapshot: SubtitleLearningCanonicalCueSnapshot,
        sourceFPS: Double,
        language: String
    ) throws -> SubtitleLearningProposal? {
        guard artifact.language == language,
              let trustReceipt = artifactStore.validatedTrustReceipt(for: artifact),
              trustReceipt.isReleaseEligible,
              let payload = artifactStore.validatedPayload(for: artifact) else {
            throw SubtitleLearningArtifactProposalRuntimeError.invalidArtifact
        }
        let model: SubtitleLearningBoundaryTimingModel
        do {
            model = try SubtitleLearningBoundaryTimingModel.decode(data: payload)
        } catch {
            throw SubtitleLearningArtifactProposalRuntimeError.invalidArtifact
        }
        guard model.language == language,
              model.isRuntimeEligible,
              Set(model.featureNames) == Self.boundaryFeatureNames else {
            throw SubtitleLearningArtifactProposalRuntimeError.invalidArtifact
        }

        let fps = FrameClockSync.normalizeFPS(sourceFPS)
        let boundaries = zip(snapshot.cues, snapshot.cues.dropFirst()).compactMap {
            left, right -> SubtitleLearningBoundaryTimingCueInput? in
            guard right.startFrame > left.endFrame else { return nil }
            return SubtitleLearningBoundaryTimingCueInput(
                leftCueID: left.cueID,
                rightCueID: right.cueID,
                input: SubtitleLearningBoundaryTimingRuntimeInput(
                    leftEndFrame: left.endFrame,
                    rightStartFrame: right.startFrame,
                    sourceFPS: fps,
                    features: Self.boundaryFeatures(left: left, right: right, fps: fps)
                )
            )
        }
        guard !boundaries.isEmpty else { return nil }
        guard let proposal = SubtitleLearningBoundaryTimingProposalRuntime.propose(
            model: model,
            generation: snapshot.generation,
            sourceRevision: snapshot.sourceRevision,
            language: language,
            sourceCues: snapshot.cues,
            boundaries: boundaries,
            artifactID: artifact.artifactID
        ) else {
            throw SubtitleLearningArtifactProposalRuntimeError.invalidArtifact
        }
        return proposal
    }

    private func makeLLMProposal(
        artifact: SubtitleLearningArtifactDescriptor,
        snapshot: SubtitleLearningCanonicalCueSnapshot,
        language: String,
        onProgress: (@Sendable (Double) -> Void)?
    ) async throws -> SubtitleLearningProposal? {
        guard artifact.language == language,
              let trustReceipt = artifactStore.validatedTrustReceipt(for: artifact),
              trustReceipt.isReleaseEligible,
              let payload = artifactStore.validatedPayload(for: artifact) else {
            throw SubtitleLearningArtifactProposalRuntimeError.invalidArtifact
        }
        let extractionPlan: SubtitleLearningLLMAdapterExtractionPlan
        do {
            extractionPlan = try SubtitleLearningLLMAdapterExtractionPlan.make(from: payload)
        } catch {
            throw SubtitleLearningArtifactProposalRuntimeError.invalidArtifact
        }
        let adapter = extractionPlan.descriptor
        guard adapter.language == language,
              adapter.isRuntimeEligible,
              trustReceipt.modelID == adapter.baseModel.id,
              trustReceipt.modelRevision == adapter.baseModel.revision,
              let modelID = Self.modelID(for: adapter.baseModel.id),
              let catalog = AIModelCatalogStore.descriptor(for: modelID),
              catalog.isRuntimeBound,
              catalog.modelRepository == adapter.baseModel.repository,
              catalog.revision == adapter.baseModel.revision,
              catalog.modelLicense == adapter.baseModel.modelLicense,
              adapter.isCompatible(
                with: SubtitleLearningLLMAdapterCompatibility(
                    modelID: adapter.baseModel.id,
                    modelRevision: catalog.revision,
                    runtimeName: "MLX LM LoRA/PEFT",
                    mlxSwiftVersion: catalog.mlxSwiftVersion,
                    mlxSwiftLMVersion: catalog.mlxSwiftLMVersion
                )
              ) else {
            throw SubtitleLearningArtifactProposalRuntimeError.incompatibleModel
        }
        guard AIModelInstaller.installState(for: modelID, rootURL: modelRootURL) == .installed else {
            throw SubtitleLearningArtifactProposalRuntimeError.modelUnavailable
        }

        let extractionURL = temporaryDirectory.appendingPathComponent(
            "taption-subtitle-learning-\(artifact.artifactID.uuidString)-\(UUID().uuidString)",
            isDirectory: true
        )
        defer { try? FileManager.default.removeItem(at: extractionURL) }
        let adapterURL: URL
        do {
            adapterURL = try extractionPlan.materializeAdapter(payload, to: extractionURL)
        } catch {
            throw SubtitleLearningArtifactProposalRuntimeError.invalidArtifact
        }

        let chunks = snapshot.cues.chunked(maximumCount: 24)
        var changes: [SubtitleLearningCueChange] = []
        for (index, cues) in chunks.enumerated() {
            try Task.checkCancellation()
            let prompt = try Self.llmPrompt(language: language, cues: cues)
            let output = try await llmRuntime.generate(
                prompt: prompt,
                modelID: modelID,
                rootURL: modelRootURL,
                maxTokens: max(512, cues.count * 64 + 128),
                adapterDirectory: adapterURL,
                onProgress: nil
            )
            changes.append(contentsOf: try Self.llmChanges(from: output, sourceCues: cues))
            onProgress?(0.1 + 0.9 * Double(index + 1) / Double(chunks.count))
        }
        guard !changes.isEmpty else { return nil }
        let proposal = SubtitleLearningProposal(
            generation: snapshot.generation,
            sourceRevision: snapshot.sourceRevision,
            language: language,
            kind: .llmAdapter,
            sourceCues: snapshot.cues,
            cues: changes,
            artifactID: artifact.artifactID
        )
        guard (try? SubtitleLearningProposalValidator.validate(
            proposal: proposal,
            against: snapshot
        )) != nil else {
            throw SubtitleLearningArtifactProposalRuntimeError.invalidModelOutput
        }
        return proposal
    }

    static func llmChanges(
        from output: String,
        sourceCues: [SubtitleLearningCueSnapshot]
    ) throws -> [SubtitleLearningCueChange] {
        guard let data = output.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(LLMOutput.self, from: data),
              decoded.cues.count == sourceCues.count,
              decoded.cues.map(\.cueID) == sourceCues.map(\.cueID),
              Set(decoded.cues.map(\.cueID)).count == decoded.cues.count else {
            throw SubtitleLearningArtifactProposalRuntimeError.invalidModelOutput
        }
        var changes: [SubtitleLearningCueChange] = []
        for (source, proposed) in zip(sourceCues, decoded.cues) {
            let text = proposed.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else {
                throw SubtitleLearningArtifactProposalRuntimeError.invalidModelOutput
            }
            if text != source.text {
                changes.append(SubtitleLearningCueChange(cueID: source.cueID, text: text))
            }
        }
        return changes
    }

    private static func llmPrompt(
        language: String,
        cues: [SubtitleLearningCueSnapshot]
    ) throws -> String {
        let input = cues.map { LLMInputCue(cueID: $0.cueID, text: $0.text) }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(input)
        guard let json = String(data: data, encoding: .utf8) else {
            throw SubtitleLearningArtifactProposalRuntimeError.invalidModelOutput
        }
        return """
        Apply the learned \(language) subtitle corrections. Preserve meaning, cue order, and every cueID. Return exactly one JSON object and no commentary: {"cues":[{"cueID":"ID","text":"corrected text"}]}. Include every input cue exactly once.
        source_cues=\(json)
        """
    }

    private static func boundaryFeatures(
        left: SubtitleLearningCueSnapshot,
        right: SubtitleLearningCueSnapshot,
        fps: Double
    ) -> [String: Double] {
        let leftCharacters = compactCharacterCount(left.text)
        let rightCharacters = compactCharacterCount(right.text)
        let leftDuration = Double(left.endFrame - left.startFrame) / fps
        let rightDuration = Double(right.endFrame - right.startFrame) / fps
        let leftTrimmed = left.text.trimmingCharacters(in: .whitespacesAndNewlines)
        let rightTrimmed = right.text.trimmingCharacters(in: .whitespacesAndNewlines)
        return [
            "vad_gap_seconds": Double(right.startFrame - left.endFrame) / fps,
            "left_duration_seconds": leftDuration,
            "right_duration_seconds": rightDuration,
            "left_character_count": Double(leftCharacters),
            "right_character_count": Double(rightCharacters),
            "left_characters_per_second": Double(leftCharacters) / max(leftDuration, 1 / fps),
            "right_characters_per_second": Double(rightCharacters) / max(rightDuration, 1 / fps),
            "left_ends_question": leftTrimmed.hasSuffix("?") || leftTrimmed.hasSuffix("？") ? 1 : 0,
            "left_ends_exclamation": leftTrimmed.hasSuffix("!") || leftTrimmed.hasSuffix("！") ? 1 : 0,
            "right_starts_dialogue_marker": ["-", "–", "—", "·"].contains {
                rightTrimmed.hasPrefix($0)
            } ? 1 : 0
        ]
    }

    private static func compactCharacterCount(_ text: String) -> Int {
        text.reduce(into: 0) { count, character in
            if !character.isWhitespace { count += 1 }
        }
    }

    private static func modelID(for trainerID: String) -> AIModelID? {
        switch trainerID.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "qwen3-1.7b-4bit", AIModelID.qwen3_1_7b_4bit.rawValue:
            return .qwen3_1_7b_4bit
        case "qwen3-4b-4bit", AIModelID.qwen3_4b_4bit.rawValue:
            return .qwen3_4b_4bit
        default:
            return nil
        }
    }
}

private nonisolated struct LLMInputCue: Encodable, Sendable {
    let cueID: String
    let text: String
}

private nonisolated struct LLMOutput: Decodable, Sendable {
    let cues: [LLMOutputCue]
}

private nonisolated struct LLMOutputCue: Decodable, Sendable {
    let cueID: String
    let text: String
}

private extension Array {
    func chunked(maximumCount: Int) -> [[Element]] {
        guard maximumCount > 0 else { return [] }
        return stride(from: 0, to: count, by: maximumCount).map {
            Array(self[$0..<Swift.min($0 + maximumCount, count)])
        }
    }
}
