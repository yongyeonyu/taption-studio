import Foundation

/// Errors raised while decoding or executing the Mac trainer's compact
/// Boundary/Timing contract. No model SDK is needed to inspect or run it.
public nonisolated enum SubtitleLearningBoundaryTimingModelError: Error, Equatable, Sendable {
    case invalidData
    case unsupportedSchema(String)
    case invalidContract(String)
    case invalidInput
    case notPromotionEligible
}

public nonisolated struct SubtitleLearningBoundaryTimingNormalization: Codable, Equatable, Sendable {
    public let mean: [Double]
    public let scale: [Double]

    public init(mean: [Double], scale: [Double]) {
        self.mean = mean
        self.scale = scale
    }
}

public nonisolated struct SubtitleLearningBoundaryTimingTrainingMetadata: Codable, Equatable, Sendable {
    public let sampleCount: Int
    public let split: String
    public let ridge: Double

    public init(sampleCount: Int, split: String, ridge: Double) {
        self.sampleCount = sampleCount
        self.split = split
        self.ridge = ridge
    }

    private enum CodingKeys: String, CodingKey {
        case sampleCount = "sample_count"
        case split
        case ridge
    }
}

public nonisolated struct SubtitleLearningBoundaryTimingValidationMetadata: Codable, Equatable, Sendable {
    public let sampleCount: Int?
    public let maeRatio: Double?
    public let baselineMAERatio: Double?
    public let maeFrames: Double?
    public let promotionEligible: Bool

    public init(
        sampleCount: Int? = nil,
        maeRatio: Double? = nil,
        baselineMAERatio: Double? = nil,
        maeFrames: Double? = nil,
        promotionEligible: Bool
    ) {
        self.sampleCount = sampleCount
        self.maeRatio = maeRatio
        self.baselineMAERatio = baselineMAERatio
        self.maeFrames = maeFrames
        self.promotionEligible = promotionEligible
    }

    private enum CodingKeys: String, CodingKey {
        case sampleCount = "sample_count"
        case maeRatio = "mae_ratio"
        case baselineMAERatio = "baseline_mae_ratio"
        case maeFrames = "mae_frames"
        case promotionEligible = "promotion_eligible"
    }
}

/// The immutable frame/features input shared by a proposal runtime call.
/// `features` are numeric trainer features only; frame bounds remain separate
/// so a model can never manufacture a frame outside the source gap.
public nonisolated struct SubtitleLearningBoundaryTimingRuntimeInput: Codable, Equatable, Sendable {
    public let leftEndFrame: Int
    public let rightStartFrame: Int
    public let sourceFPS: Double
    public let features: [String: Double]

    public init(
        leftEndFrame: Int,
        rightStartFrame: Int,
        sourceFPS: Double,
        features: [String: Double]
    ) {
        self.leftEndFrame = leftEndFrame
        self.rightStartFrame = rightStartFrame
        self.sourceFPS = sourceFPS
        self.features = features
    }

    public init(
        leftEndFrame: Int,
        rightStartFrame: Int,
        sourceFPS: Double,
        featureValues: [String: Double]
    ) {
        self.init(
            leftEndFrame: leftEndFrame,
            rightStartFrame: rightStartFrame,
            sourceFPS: sourceFPS,
            features: featureValues
        )
    }

    public var featureValues: [String: Double] { features }
}

public nonisolated struct SubtitleLearningBoundaryTimingPrediction: Equatable, Sendable {
    public let boundaryFrame: Int
    public let predictedRatio: Double
    public let wasClamped: Bool

    public init(boundaryFrame: Int, predictedRatio: Double, wasClamped: Bool = false) {
        self.boundaryFrame = boundaryFrame
        self.predictedRatio = predictedRatio
        self.wasClamped = wasClamped
    }
}

/// Foundation-only decoder for `boundary_timing.json` emitted by the Mac
/// trainer. Its linear model is intentionally small and deterministic; this
/// type performs no media decoding and imports no app or ML runtime types.
public nonisolated struct SubtitleLearningBoundaryTimingModel: Codable, Equatable, Sendable {
    public static let schema = "taption.subtitle_learning_boundary_timing.v1"
    public static let artifactType = "boundary_timing_model"
    public static let modelType = "normalized_ridge_linear_v1"

    public let schema: String
    public let artifactType: String
    public let modelType: String
    public let language: String
    public let version: String
    public let featureNames: [String]
    public let normalization: SubtitleLearningBoundaryTimingNormalization
    public let weights: [Double]
    public let sourceMediaIDs: [String]
    public let training: SubtitleLearningBoundaryTimingTrainingMetadata
    public let validation: SubtitleLearningBoundaryTimingValidationMetadata

    public init(
        schema: String = Self.schema,
        artifactType: String = Self.artifactType,
        modelType: String = Self.modelType,
        language: String,
        version: String,
        featureNames: [String],
        normalization: SubtitleLearningBoundaryTimingNormalization,
        weights: [Double],
        sourceMediaIDs: [String],
        training: SubtitleLearningBoundaryTimingTrainingMetadata,
        validation: SubtitleLearningBoundaryTimingValidationMetadata
    ) {
        self.schema = schema
        self.artifactType = artifactType
        self.modelType = modelType
        self.language = language
        self.version = version
        self.featureNames = featureNames
        self.normalization = normalization
        self.weights = weights
        self.sourceMediaIDs = sourceMediaIDs
        self.training = training
        self.validation = validation
    }

    public static func decode(data: Data) throws -> Self {
        guard !data.isEmpty else { throw SubtitleLearningBoundaryTimingModelError.invalidData }
        do {
            return try JSONDecoder().decode(Self.self, from: data)
        } catch let error as SubtitleLearningBoundaryTimingModelError {
            throw error
        } catch {
            throw SubtitleLearningBoundaryTimingModelError.invalidData
        }
    }

    public var isStructurallyValid: Bool {
        guard schema == Self.schema,
              artifactType == Self.artifactType,
              modelType == Self.modelType,
              CustomSubtitlePolicyLanguageKey.normalized(language) == language,
              !version.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !featureNames.isEmpty,
              featureNames == featureNames.sorted(),
              Set(featureNames).count == featureNames.count,
              featureNames.allSatisfy({ !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }),
              normalization.mean.count == featureNames.count,
              normalization.scale.count == featureNames.count,
              normalization.mean.allSatisfy(\.isFinite),
              normalization.scale.allSatisfy({ $0.isFinite && $0 > 0 }),
              weights.count == featureNames.count + 1,
              weights.allSatisfy(\.isFinite),
              !sourceMediaIDs.isEmpty,
              sourceMediaIDs.allSatisfy({ !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }),
              training.sampleCount > 0,
              training.split == "source_media_disjoint",
              training.ridge.isFinite,
              training.ridge >= 0 else {
            return false
        }
        guard validation.sampleCount.map({ $0 >= 0 }) ?? true,
              validation.maeRatio.map({ $0.isFinite && $0 >= 0 }) ?? true,
              validation.baselineMAERatio.map({ $0.isFinite && $0 >= 0 }) ?? true,
              validation.maeFrames.map({ $0.isFinite && $0 >= 0 }) ?? true else {
            return false
        }
        if validation.promotionEligible {
            guard let mae = validation.maeRatio,
                  let baseline = validation.baselineMAERatio,
                  let sampleCount = validation.sampleCount,
                  sampleCount > 0,
                  mae <= baseline + 1e-12 else { return false }
        }
        return true
    }

    public var isRuntimeEligible: Bool {
        isStructurallyValid && validation.promotionEligible
    }

    public func prediction(
        for input: SubtitleLearningBoundaryTimingRuntimeInput
    ) throws -> SubtitleLearningBoundaryTimingPrediction {
        guard isStructurallyValid else {
            throw SubtitleLearningBoundaryTimingModelError.invalidContract("metadata")
        }
        guard validation.promotionEligible else {
            throw SubtitleLearningBoundaryTimingModelError.notPromotionEligible
        }
        guard input.leftEndFrame >= 0,
              input.rightStartFrame > input.leftEndFrame,
              input.sourceFPS.isFinite,
              input.sourceFPS > 0,
              Set(input.features.keys) == Set(featureNames),
              input.features.values.allSatisfy(\.isFinite) else {
            throw SubtitleLearningBoundaryTimingModelError.invalidInput
        }
        let normalized = featureNames.enumerated().map { index, name in
            ((input.features[name]! - normalization.mean[index]))
                / normalization.scale[index]
        }
        guard normalized.allSatisfy(\.isFinite) else {
            throw SubtitleLearningBoundaryTimingModelError.invalidInput
        }
        var ratio = weights[0]
        for (weight, value) in zip(weights.dropFirst(), normalized) {
            ratio += weight * value
        }
        guard ratio.isFinite else {
            throw SubtitleLearningBoundaryTimingModelError.invalidContract("output")
        }
        let boundedRatio = min(1, max(0, ratio))
        let gap = input.rightStartFrame - input.leftEndFrame
        let rawOffset = Int((boundedRatio * Double(gap)).rounded())
        let boundaryFrame = min(
            input.rightStartFrame,
            input.leftEndFrame + max(1, rawOffset)
        )
        return SubtitleLearningBoundaryTimingPrediction(
            boundaryFrame: boundaryFrame,
            predictedRatio: boundedRatio,
            wasClamped: boundedRatio != ratio
        )
    }

    public func predict(
        for input: SubtitleLearningBoundaryTimingRuntimeInput
    ) -> SubtitleLearningBoundaryTimingPrediction? {
        try? prediction(for: input)
    }

    private enum CodingKeys: String, CodingKey {
        case schema
        case artifactType = "artifact_type"
        case modelType = "model_type"
        case language
        case version
        case featureNames = "feature_names"
        case normalization
        case weights
        case sourceMediaIDs = "source_media_ids"
        case training
        case validation
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            schema: try container.decode(String.self, forKey: .schema),
            artifactType: try container.decode(String.self, forKey: .artifactType),
            modelType: try container.decode(String.self, forKey: .modelType),
            language: try container.decode(String.self, forKey: .language),
            version: try container.decode(String.self, forKey: .version),
            featureNames: try container.decode([String].self, forKey: .featureNames),
            normalization: try container.decode(
                SubtitleLearningBoundaryTimingNormalization.self,
                forKey: .normalization
            ),
            weights: try container.decode([Double].self, forKey: .weights),
            sourceMediaIDs: try container.decode([String].self, forKey: .sourceMediaIDs),
            training: try container.decode(
                SubtitleLearningBoundaryTimingTrainingMetadata.self,
                forKey: .training
            ),
            validation: try container.decode(
                SubtitleLearningBoundaryTimingValidationMetadata.self,
                forKey: .validation
            )
        )
        guard isStructurallyValid else {
            if schema != Self.schema {
                throw SubtitleLearningBoundaryTimingModelError.unsupportedSchema(schema)
            }
            throw SubtitleLearningBoundaryTimingModelError.invalidContract("metadata")
        }
    }
}

/// Proposal-runtime aliases keep the contract easy to discover for package
/// consumers while retaining the fully qualified names above.
public typealias BoundaryTimingModel = SubtitleLearningBoundaryTimingModel
public typealias BoundaryTimingProposalInput = SubtitleLearningBoundaryTimingRuntimeInput
public typealias BoundaryTimingProposal = SubtitleLearningBoundaryTimingPrediction
