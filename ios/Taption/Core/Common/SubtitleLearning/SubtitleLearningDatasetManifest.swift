import CryptoKit
import Foundation

/// One local training example. Frame ranges bind the example to the source
/// subtitle revision without changing the canonical subtitle document.
nonisolated struct SubtitleLearningDatasetExample: Codable, Equatable, Sendable {
    let id: UUID
    let rawText: String
    let targetText: String
    let startFrame: Int
    let endFrame: Int

    init(
        id: UUID = UUID(),
        rawText: String,
        targetText: String,
        startFrame: Int,
        endFrame: Int
    ) {
        self.id = id
        self.rawText = rawText
        self.targetText = targetText
        self.startFrame = startFrame
        self.endFrame = endFrame
    }
}

nonisolated enum SubtitleLearningDatasetValidationError: Error, Equatable, Sendable {
    case invalidSchema
    case invalidDatasetID
    case invalidLanguage
    case invalidSourceRevision
    case emptyDataset
    case tooManyExamples
    case duplicateExampleID
    case invalidExampleText
    case invalidFrameRange
    case unsortedExamples
    case invalidDigestFormat
    case digestMismatch
}

/// Revision-pinned, tamper-evident dataset metadata for local learning.
nonisolated struct SubtitleLearningDatasetManifest: Codable, Equatable, Sendable {
    static let schema = "taption.subtitle_learning_dataset.v1"
    static let maximumExampleCount = 50_000
    static let maximumTextLength = 20_000

    let schemaVersion: String
    let datasetID: UUID
    let language: String
    let sourceRevision: Int
    let examples: [SubtitleLearningDatasetExample]
    let manifestDigest: String

    init(
        datasetID: UUID = UUID(),
        language: String,
        sourceRevision: Int,
        examples: [SubtitleLearningDatasetExample],
        manifestDigest: String? = nil
    ) {
        self.schemaVersion = Self.schema
        self.datasetID = datasetID
        self.language = language
        self.sourceRevision = sourceRevision
        self.examples = examples
        self.manifestDigest = manifestDigest ?? Self.digest(
            datasetID: datasetID,
            language: language,
            sourceRevision: sourceRevision,
            examples: examples
        )
    }

    var isValid: Bool {
        (try? validate()) != nil
    }

    func validate() throws {
        guard schemaVersion == Self.schema else { throw SubtitleLearningDatasetValidationError.invalidSchema }
        guard datasetID.uuidString != "00000000-0000-0000-0000-000000000000" else {
            throw SubtitleLearningDatasetValidationError.invalidDatasetID
        }
        try validateBody()
    }

    private func validateBody() throws {
        guard let normalized = CustomSubtitlePolicyLanguageKey.normalized(language),
              normalized == language else {
            throw SubtitleLearningDatasetValidationError.invalidLanguage
        }
        guard sourceRevision >= 0 else {
            throw SubtitleLearningDatasetValidationError.invalidSourceRevision
        }
        guard !examples.isEmpty else {
            throw SubtitleLearningDatasetValidationError.emptyDataset
        }
        guard examples.count <= Self.maximumExampleCount else {
            throw SubtitleLearningDatasetValidationError.tooManyExamples
        }

        var seen = Set<UUID>()
        var priorStartFrame: Int?
        for example in examples {
            guard seen.insert(example.id).inserted else {
                throw SubtitleLearningDatasetValidationError.duplicateExampleID
            }
            let raw = example.rawText.trimmingCharacters(in: .whitespacesAndNewlines)
            let target = example.targetText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !raw.isEmpty, !target.isEmpty,
                  raw.count <= Self.maximumTextLength,
                  target.count <= Self.maximumTextLength else {
                throw SubtitleLearningDatasetValidationError.invalidExampleText
            }
            guard example.startFrame >= 0, example.endFrame > example.startFrame else {
                throw SubtitleLearningDatasetValidationError.invalidFrameRange
            }
            if let priorStartFrame, example.startFrame < priorStartFrame {
                throw SubtitleLearningDatasetValidationError.unsortedExamples
            }
            priorStartFrame = example.startFrame
        }

        guard manifestDigest.count == 64,
              manifestDigest.allSatisfy({ "0123456789abcdef".contains($0) }) else {
            throw SubtitleLearningDatasetValidationError.invalidDigestFormat
        }
        guard manifestDigest == Self.digest(
            datasetID: datasetID,
            language: language,
            sourceRevision: sourceRevision,
            examples: examples
        ) else {
            throw SubtitleLearningDatasetValidationError.digestMismatch
        }
    }

    static func digest(
        datasetID: UUID,
        language: String,
        sourceRevision: Int,
        examples: [SubtitleLearningDatasetExample]
    ) -> String {
        let payload = CanonicalPayload(
            schemaVersion: Self.schema,
            datasetID: datasetID,
            language: language,
            sourceRevision: sourceRevision,
            examples: examples
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let data = (try? encoder.encode(payload)) ?? Data()
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private struct CanonicalPayload: Codable, Sendable {
        let schemaVersion: String
        let datasetID: UUID
        let language: String
        let sourceRevision: Int
        let examples: [SubtitleLearningDatasetExample]
    }
}
