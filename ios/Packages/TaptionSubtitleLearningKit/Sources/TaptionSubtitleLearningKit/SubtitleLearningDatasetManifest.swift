import CryptoKit
import Foundation

/// Provenance for a dataset is persisted without retaining the user's media
/// path.  The picker owns the URL/bookmark lifetime; this value only records
/// the source contract that was admitted for training.
public nonisolated enum SubtitleLearningDatasetSourceKind: String, Codable, CaseIterable, Sendable {
    case currentProject
    case files
    case photosAlbum
}

public nonisolated enum SubtitleLearningGroundTruth: String, Codable, Sendable {
    case reviewed
    case weak
}

public nonisolated enum SubtitleLearningDatasetSplit: String, Codable, Sendable {
    case train
    case validation
    case test
    case rejected
}

public nonisolated struct SubtitleLearningTimebase: Codable, Equatable, Sendable {
    public let numerator: Int
    public let denominator: Int

    public init(numerator: Int = 1, denominator: Int = 1) {
        self.numerator = numerator
        self.denominator = denominator
    }

    public var isValid: Bool {
        numerator > 0 && denominator > 0
    }
}

/// One local training example. Frame ranges bind the example to the source
/// subtitle revision without changing the canonical subtitle document.
public nonisolated struct SubtitleLearningDatasetExample: Codable, Equatable, Sendable {
    public let id: UUID
    /// Stable, privacy-safe source identity. All examples from one source must
    /// remain in the same split to prevent cue leakage into the holdout set.
    public let sourceID: String
    public let rawText: String
    public let targetText: String
    public let startFrame: Int
    public let endFrame: Int
    /// Optional pre-review/raw cue range. When present it is retained as
    /// supervision provenance while `startFrame/endFrame` remain the reviewed
    /// canonical target range.
    public let originalStartFrame: Int?
    public let originalEndFrame: Int?
    public let groundTruth: SubtitleLearningGroundTruth
    public let split: SubtitleLearningDatasetSplit

    public init(
        id: UUID = UUID(),
        sourceID: String = "current-project",
        rawText: String,
        targetText: String,
        startFrame: Int,
        endFrame: Int,
        originalStartFrame: Int? = nil,
        originalEndFrame: Int? = nil,
        groundTruth: SubtitleLearningGroundTruth = .reviewed,
        split: SubtitleLearningDatasetSplit = .train
    ) {
        self.id = id
        self.sourceID = sourceID
        self.rawText = rawText
        self.targetText = targetText
        self.startFrame = startFrame
        self.endFrame = endFrame
        self.originalStartFrame = originalStartFrame
        self.originalEndFrame = originalEndFrame
        self.groundTruth = groundTruth
        self.split = split
    }

    private enum CodingKeys: String, CodingKey {
        case id, sourceID, rawText, targetText, startFrame, endFrame
        case originalStartFrame, originalEndFrame, groundTruth, split
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try container.decode(UUID.self, forKey: .id),
            sourceID: try container.decodeIfPresent(String.self, forKey: .sourceID)
                ?? "current-project",
            rawText: try container.decode(String.self, forKey: .rawText),
            targetText: try container.decode(String.self, forKey: .targetText),
            startFrame: try container.decode(Int.self, forKey: .startFrame),
            endFrame: try container.decode(Int.self, forKey: .endFrame),
            originalStartFrame: try container.decodeIfPresent(Int.self, forKey: .originalStartFrame),
            originalEndFrame: try container.decodeIfPresent(Int.self, forKey: .originalEndFrame),
            groundTruth: try container.decodeIfPresent(
                SubtitleLearningGroundTruth.self,
                forKey: .groundTruth
            ) ?? .reviewed,
            split: try container.decodeIfPresent(
                SubtitleLearningDatasetSplit.self,
                forKey: .split
            ) ?? .train
        )
    }
}

public nonisolated enum SubtitleLearningDatasetValidationError: Error, Equatable, Sendable {
    case invalidSchema
    case invalidDatasetID
    case invalidLanguage
    case invalidSourceRevision
    case emptyDataset
    case tooManyExamples
    case duplicateExampleID
    case invalidExampleText
    case invalidFrameRange
    case invalidOriginalFrameRange
    case unsortedExamples
    case invalidDigestFormat
    case digestMismatch
    case invalidSourceID
    case invalidMetadata
    case sourceSplitLeak
    case weakGroundTruthInTrainingSplit
}

/// Revision-pinned, tamper-evident dataset metadata for local learning.
public nonisolated struct SubtitleLearningDatasetManifest: Codable, Equatable, Sendable {
    public static let schema = "taption.subtitle_learning_dataset.v1"
    public static let maximumExampleCount = 50_000
    public static let maximumTextLength = 20_000

    public let schemaVersion: String
    public let datasetID: UUID
    public let language: String
    public let sourceRevision: Int
    public let examples: [SubtitleLearningDatasetExample]
    public let sourceKind: SubtitleLearningDatasetSourceKind
    public let mediaFPS: Double?
    public let timebase: SubtitleLearningTimebase
    public let rejectedExampleCount: Int
    public let manifestDigest: String

    public init(
        datasetID: UUID = UUID(),
        schemaVersion: String = Self.schema,
        language: String,
        sourceRevision: Int,
        examples: [SubtitleLearningDatasetExample],
        sourceKind: SubtitleLearningDatasetSourceKind = .currentProject,
        mediaFPS: Double? = nil,
        timebase: SubtitleLearningTimebase = .init(),
        rejectedExampleCount: Int = 0,
        manifestDigest: String? = nil
    ) {
        self.schemaVersion = schemaVersion
        self.datasetID = datasetID
        self.language = language
        self.sourceRevision = sourceRevision
        self.examples = examples
        self.sourceKind = sourceKind
        self.mediaFPS = mediaFPS
        self.timebase = timebase
        self.rejectedExampleCount = max(0, rejectedExampleCount)
        self.manifestDigest = manifestDigest ?? Self.digest(
            datasetID: datasetID,
            language: language,
            sourceRevision: sourceRevision,
            examples: examples,
            sourceKind: sourceKind,
            mediaFPS: mediaFPS,
            timebase: timebase,
            rejectedExampleCount: max(0, rejectedExampleCount)
        )
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, datasetID, language, sourceRevision, examples
        case sourceKind, mediaFPS, timebase, rejectedExampleCount, manifestDigest
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            datasetID: try container.decode(UUID.self, forKey: .datasetID),
            schemaVersion: try container.decodeIfPresent(String.self, forKey: .schemaVersion)
                ?? Self.schema,
            language: try container.decode(String.self, forKey: .language),
            sourceRevision: try container.decode(Int.self, forKey: .sourceRevision),
            examples: try container.decode([SubtitleLearningDatasetExample].self, forKey: .examples),
            sourceKind: try container.decodeIfPresent(
                SubtitleLearningDatasetSourceKind.self,
                forKey: .sourceKind
            ) ?? .currentProject,
            mediaFPS: try container.decodeIfPresent(Double.self, forKey: .mediaFPS),
            timebase: try container.decodeIfPresent(
                SubtitleLearningTimebase.self,
                forKey: .timebase
            ) ?? .init(),
            rejectedExampleCount: try container.decodeIfPresent(
                Int.self,
                forKey: .rejectedExampleCount
            ) ?? 0,
            manifestDigest: try container.decode(String.self, forKey: .manifestDigest)
        )
    }

    public var isValid: Bool {
        (try? validate()) != nil
    }

    public func validate() throws {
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
        guard timebase.isValid,
              rejectedExampleCount >= 0,
              mediaFPS.map({ $0.isFinite && $0 > 0 }) ?? true else {
            throw SubtitleLearningDatasetValidationError.invalidMetadata
        }
        guard !examples.isEmpty else {
            throw SubtitleLearningDatasetValidationError.emptyDataset
        }
        guard examples.count <= Self.maximumExampleCount else {
            throw SubtitleLearningDatasetValidationError.tooManyExamples
        }

        var seen = Set<UUID>()
        var priorStartFrameBySource: [String: Int] = [:]
        var splitBySource: [String: SubtitleLearningDatasetSplit] = [:]
        for example in examples {
            guard seen.insert(example.id).inserted else {
                throw SubtitleLearningDatasetValidationError.duplicateExampleID
            }
            let sourceID = example.sourceID.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !sourceID.isEmpty,
                  sourceID.count <= 512,
                  !sourceID.contains("/"),
                  !sourceID.contains("\\") else {
                throw SubtitleLearningDatasetValidationError.invalidSourceID
            }
            if let existingSplit = splitBySource[sourceID], existingSplit != example.split {
                throw SubtitleLearningDatasetValidationError.sourceSplitLeak
            }
            splitBySource[sourceID] = example.split
            if example.groundTruth == .weak,
               example.split != .rejected {
                throw SubtitleLearningDatasetValidationError.weakGroundTruthInTrainingSplit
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
            switch (example.originalStartFrame, example.originalEndFrame) {
            case (nil, nil):
                break
            case let (.some(originalStart), .some(originalEnd))
                where originalStart >= 0 && originalEnd > originalStart:
                break
            default:
                throw SubtitleLearningDatasetValidationError.invalidOriginalFrameRange
            }
            if let priorStartFrame = priorStartFrameBySource[sourceID],
               example.startFrame < priorStartFrame {
                throw SubtitleLearningDatasetValidationError.unsortedExamples
            }
            priorStartFrameBySource[sourceID] = example.startFrame
        }

        guard manifestDigest.count == 64,
              manifestDigest.allSatisfy({ "0123456789abcdef".contains($0) }) else {
            throw SubtitleLearningDatasetValidationError.invalidDigestFormat
        }
        guard manifestDigest == Self.digest(
            datasetID: datasetID,
            language: language,
            sourceRevision: sourceRevision,
            examples: examples,
            sourceKind: sourceKind,
            mediaFPS: mediaFPS,
            timebase: timebase,
            rejectedExampleCount: rejectedExampleCount
        ) else {
            throw SubtitleLearningDatasetValidationError.digestMismatch
        }
    }

    public static func digest(
        datasetID: UUID,
        language: String,
        sourceRevision: Int,
        examples: [SubtitleLearningDatasetExample],
        sourceKind: SubtitleLearningDatasetSourceKind = .currentProject,
        mediaFPS: Double? = nil,
        timebase: SubtitleLearningTimebase = .init(),
        rejectedExampleCount: Int = 0
    ) -> String {
        let payload = CanonicalPayload(
            schemaVersion: Self.schema,
            datasetID: datasetID,
            language: language,
            sourceRevision: sourceRevision,
            examples: examples,
            sourceKind: sourceKind,
            mediaFPS: mediaFPS,
            timebase: timebase,
            rejectedExampleCount: rejectedExampleCount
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
        let sourceKind: SubtitleLearningDatasetSourceKind
        let mediaFPS: Double?
        let timebase: SubtitleLearningTimebase
        let rejectedExampleCount: Int
    }

    /// Assigns whole source identities to one split. The holdout assignment is
    /// deterministic and never scatters cues from one video/project across
    /// train and validation/test.
    public static func sourceDisjointExamples(
        _ examples: [SubtitleLearningDatasetExample]
    ) -> [SubtitleLearningDatasetExample] {
        let sourceIDs = Array(Set(examples.map(\.sourceID))).sorted()
        let splitBySource = Dictionary(uniqueKeysWithValues: sourceIDs.enumerated().map { index, sourceID in
            let split: SubtitleLearningDatasetSplit
            switch index {
            case 0 where sourceIDs.count >= 3: split = .test
            case 1 where sourceIDs.count >= 3: split = .validation
            default: split = .train
            }
            return (sourceID, split)
        })
        return examples.map { example in
            SubtitleLearningDatasetExample(
                id: example.id,
                sourceID: example.sourceID,
                rawText: example.rawText,
                targetText: example.targetText,
                startFrame: example.startFrame,
                endFrame: example.endFrame,
                originalStartFrame: example.originalStartFrame,
                originalEndFrame: example.originalEndFrame,
                groundTruth: example.groundTruth,
                split: splitBySource[example.sourceID] ?? .train
            )
        }
    }
}
