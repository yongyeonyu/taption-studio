import CryptoKit
import Foundation

public enum SubtitleBoundaryMLPModelError: Error, Equatable, Sendable {
    case resourceMissing
    case unsupportedSchema(String)
    case invalidContract(String)
    case invalidInput
}

public struct SubtitleBoundaryMLPInput: Equatable, Sendable {
    public let leftEndFrame: Int
    public let rightStartFrame: Int
    public let sourceFPS: Double
    public let leftDurationFrames: Int
    public let rightDurationFrames: Int
    public let leftText: String
    public let rightText: String

    public init(
        leftEndFrame: Int,
        rightStartFrame: Int,
        sourceFPS: Double,
        leftDurationFrames: Int,
        rightDurationFrames: Int,
        leftText: String,
        rightText: String
    ) {
        self.leftEndFrame = leftEndFrame
        self.rightStartFrame = rightStartFrame
        self.sourceFPS = sourceFPS
        self.leftDurationFrames = leftDurationFrames
        self.rightDurationFrames = rightDurationFrames
        self.leftText = leftText
        self.rightText = rightText
    }
}

public struct SubtitleBoundaryMLPOutput: Equatable, Sendable {
    public let boundaryFrame: Int
    public let predictedRatio: Double
    public let confidence: Double
}

public struct SubtitleBoundaryMLPModel: Sendable {
    public static let schema = "taption.subtitle_boundary_mlp.v1"
    public static let modelID = "taption.subtitle_boundary_mlp"
    public static let purpose = SubtitleFinalBoundaryPolicy.boundaryModelPurpose
    public static let timingDomain = SubtitleFinalBoundaryPolicy.canonicalTimingDomain
    public static let architecture = "dense_32_relu_16_relu_8_relu_sigmoid"
    public static let bundledArtifactSHA256 =
        "b168aaabe6e8f15edaca170ddf9f76f13460e5421ff0d048bde4f361f34c31e7"
    public static let featureNames = [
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

    public let modelVersion: String
    public let artifactSHA256: String
    public let codeLicense: String
    public let modelLicense: String
    public let confidence: Double
    public let sourceRevision: String
    public let trainingExampleCount: Int
    public let testMediaCount: Int
    public let testExampleCount: Int
    public let testMAERatio: Double
    public let testMAEFrames: Double
    public let ratioBaselineMAE: Double
    public let ratioBaselineMAEFrames: Double
    public let medianBaselineMAE: Double
    public let medianBaselineMAEFrames: Double

    private let normalizationMean: [Double]
    private let normalizationScale: [Double]
    private let layers: [Layer]

    public static func bundled() throws -> SubtitleBoundaryMLPModel {
        guard let resourceRoot = Bundle.module.resourceURL else {
            throw SubtitleBoundaryMLPModelError.resourceMissing
        }
        let url = resourceRoot
            .appendingPathComponent("PolicyArtifacts", isDirectory: true)
            .appendingPathComponent("subtitle_boundary_mlp_v1.json")
        guard let data = try? Data(contentsOf: url) else {
            throw SubtitleBoundaryMLPModelError.resourceMissing
        }
        guard sha256(data) == bundledArtifactSHA256 else {
            throw SubtitleBoundaryMLPModelError.invalidContract("artifact_sha256")
        }
        return try decode(data: data)
    }

    public static func decode(data: Data) throws -> SubtitleBoundaryMLPModel {
        let artifact = try JSONDecoder().decode(Artifact.self, from: data)
        guard artifact.schema == schema else {
            throw SubtitleBoundaryMLPModelError.unsupportedSchema(artifact.schema)
        }
        guard artifact.modelID == modelID,
              !artifact.modelVersion.isEmpty,
              artifact.purpose == purpose,
              artifact.timingDomain == timingDomain,
              artifact.offline,
              artifact.codeLicense.lowercased() == "taption-proprietary",
              artifact.modelLicense.lowercased() == "taption-proprietary",
              artifact.featureNames == featureNames,
              artifact.normalization.mean.count == featureNames.count,
              artifact.normalization.scale.count == featureNames.count,
              artifact.normalization.mean.allSatisfy(\.isFinite),
              artifact.normalization.scale.allSatisfy({ $0.isFinite && $0 > 0 }),
              artifact.confidence.isFinite,
              (0...1).contains(artifact.confidence),
              artifact.validation.promotionEligible,
              artifact.validation.modelTestMAERatio.isFinite,
              artifact.validation.modelTestMAERatio >= 0,
              artifact.validation.modelTestMAEFrames.isFinite,
              artifact.validation.modelTestMAEFrames >= 0,
              artifact.validation.ratioBaselineMAE.isFinite,
              artifact.validation.ratioBaselineMAE >= 0,
              artifact.validation.ratioBaselineMAEFrames.isFinite,
              artifact.validation.ratioBaselineMAEFrames >= 0,
              artifact.validation.medianBaselineMAE.isFinite,
              artifact.validation.medianBaselineMAE >= 0,
              artifact.validation.medianBaselineMAEFrames.isFinite,
              artifact.validation.medianBaselineMAEFrames >= 0,
              artifact.validation.validationMAERatio.isFinite,
              artifact.validation.validationMAERatio >= 0,
              artifact.validation.validationMedianBaselineMAE.isFinite,
              artifact.validation.validationMedianBaselineMAE >= 0,
              artifact.validation.validationMAEFrames.isFinite,
              artifact.validation.validationMAEFrames >= 0,
              artifact.validation.validationMedianBaselineMAEFrames.isFinite,
              artifact.validation.validationMedianBaselineMAEFrames >= 0,
              artifact.training.exampleCount >= 100,
              artifact.training.splitMediaCount["test", default: 0] >= 3,
              artifact.training.splitExampleCount["test", default: 0] >= 100,
              artifact.validation.modelTestMAERatio
                <= artifact.validation.ratioBaselineMAE * 0.90,
              artifact.validation.modelTestMAERatio
                < artifact.validation.medianBaselineMAE,
              artifact.validation.modelTestMAEFrames
                <= artifact.validation.medianBaselineMAEFrames * 0.98,
              artifact.validation.modelTestMAEFrames
                < artifact.validation.ratioBaselineMAEFrames,
              artifact.validation.validationMAERatio
                < artifact.validation.validationMedianBaselineMAE,
              artifact.validation.validationMAEFrames
                < artifact.validation.validationMedianBaselineMAEFrames,
              artifact.training.sourceRevision.count == 64,
              artifact.training.sourceRevision.allSatisfy(\.isHexDigit) else {
            throw SubtitleBoundaryMLPModelError.invalidContract("metadata")
        }
        let layers = try validatedLayers(
            artifact.layers,
            inputCount: featureNames.count
        )
        guard layers.map(\.outputCount) == [32, 16, 8, 1] else {
            throw SubtitleBoundaryMLPModelError.invalidContract("architecture")
        }
        return SubtitleBoundaryMLPModel(
            modelVersion: artifact.modelVersion,
            artifactSHA256: sha256(data),
            codeLicense: artifact.codeLicense,
            modelLicense: artifact.modelLicense,
            confidence: artifact.confidence,
            sourceRevision: artifact.training.sourceRevision,
            trainingExampleCount: artifact.training.exampleCount,
            testMediaCount: artifact.training.splitMediaCount["test", default: 0],
            testExampleCount: artifact.training.splitExampleCount["test", default: 0],
            testMAERatio: artifact.validation.modelTestMAERatio,
            testMAEFrames: artifact.validation.modelTestMAEFrames,
            ratioBaselineMAE: artifact.validation.ratioBaselineMAE,
            ratioBaselineMAEFrames: artifact.validation.ratioBaselineMAEFrames,
            medianBaselineMAE: artifact.validation.medianBaselineMAE,
            medianBaselineMAEFrames: artifact.validation.medianBaselineMAEFrames,
            normalizationMean: artifact.normalization.mean,
            normalizationScale: artifact.normalization.scale,
            layers: layers
        )
    }

    public func prediction(for input: SubtitleBoundaryMLPInput) throws -> SubtitleBoundaryMLPOutput {
        guard input.leftEndFrame >= 0,
              input.rightStartFrame > input.leftEndFrame,
              input.sourceFPS.isFinite,
              input.sourceFPS > 0,
              input.leftDurationFrames > 0,
              input.rightDurationFrames > 0 else {
            throw SubtitleBoundaryMLPModelError.invalidInput
        }
        let rawFeatures = Self.featureVector(for: input)
        var values = zip(rawFeatures, zip(normalizationMean, normalizationScale)).map {
            feature, normalization in
            (feature - normalization.0) / normalization.1
        }
        guard values.allSatisfy(\.isFinite) else {
            throw SubtitleBoundaryMLPModelError.invalidInput
        }
        for layer in layers {
            values = layer.output(for: values)
        }
        guard let ratio = values.only, ratio.isFinite else {
            throw SubtitleBoundaryMLPModelError.invalidContract("output")
        }
        let predictedRatio = min(1, max(0, ratio))
        let gapDuration = input.rightStartFrame - input.leftEndFrame
        let scaledOffset = predictedRatio * Double(gapDuration)
        let rawOffset = scaledOffset >= Double(Int.max)
            ? gapDuration
            : Int(scaledOffset.rounded())
        let boundaryFrame = min(
            input.rightStartFrame,
            input.leftEndFrame + max(1, rawOffset)
        )
        return SubtitleBoundaryMLPOutput(
            boundaryFrame: boundaryFrame,
            predictedRatio: predictedRatio,
            confidence: confidence
        )
    }

    public static func featureVector(for input: SubtitleBoundaryMLPInput) -> [Double] {
        let fps = input.sourceFPS
        let leftDuration = Double(max(1, input.leftDurationFrames)) / fps
        let rightDuration = Double(max(1, input.rightDurationFrames)) / fps
        let leftCharacterCount = compactCharacterCount(input.leftText)
        let rightCharacterCount = compactCharacterCount(input.rightText)
        let leftTrimmed = input.leftText.trimmingCharacters(in: .whitespacesAndNewlines)
        let rightTrimmed = input.rightText.trimmingCharacters(in: .whitespacesAndNewlines)
        return [
            Double(max(0, input.rightStartFrame - input.leftEndFrame)) / fps,
            leftDuration,
            rightDuration,
            Double(leftCharacterCount),
            Double(rightCharacterCount),
            Double(leftCharacterCount) / leftDuration,
            Double(rightCharacterCount) / rightDuration,
            leftTrimmed.hasSuffix("?") || leftTrimmed.hasSuffix("？") ? 1 : 0,
            leftTrimmed.hasSuffix("!") || leftTrimmed.hasSuffix("！") ? 1 : 0,
            rightTrimmed.hasPrefix("-")
                || rightTrimmed.hasPrefix("–")
                || rightTrimmed.hasPrefix("—") ? 1 : 0
        ]
    }

    private static func compactCharacterCount(_ text: String) -> Int {
        text.precomposedStringWithCanonicalMapping.reduce(into: 0) { count, character in
            if !character.unicodeScalars.allSatisfy(CharacterSet.whitespacesAndNewlines.contains) {
                count += 1
            }
        }
    }

    private static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data)
            .map { String(format: "%02x", $0) }
            .joined()
    }

    private static func validatedLayers(
        _ artifacts: [LayerArtifact],
        inputCount: Int
    ) throws -> [Layer] {
        guard !artifacts.isEmpty else {
            throw SubtitleBoundaryMLPModelError.invalidContract("layers")
        }
        var expectedInputCount = inputCount
        var result: [Layer] = []
        for (index, artifact) in artifacts.enumerated() {
            guard !artifact.weights.isEmpty,
                  artifact.weights.count == artifact.bias.count,
                  artifact.weights.allSatisfy({ $0.count == expectedInputCount }),
                  artifact.weights.flatMap({ $0 }).allSatisfy(\.isFinite),
                  artifact.bias.allSatisfy(\.isFinite) else {
                throw SubtitleBoundaryMLPModelError.invalidContract("layer_\(index)")
            }
            let activation: Activation
            switch artifact.activation {
            case "relu": activation = .relu
            case "sigmoid": activation = .sigmoid
            default:
                throw SubtitleBoundaryMLPModelError.invalidContract("activation_\(index)")
            }
            if index == artifacts.count - 1 {
                guard artifact.weights.count == 1, activation == .sigmoid else {
                    throw SubtitleBoundaryMLPModelError.invalidContract("terminal_layer")
                }
            } else if activation != .relu {
                throw SubtitleBoundaryMLPModelError.invalidContract("hidden_layer")
            }
            result.append(
                Layer(weights: artifact.weights, bias: artifact.bias, activation: activation)
            )
            expectedInputCount = artifact.weights.count
        }
        return result
    }
}

private extension Array {
    var only: Element? { count == 1 ? self[0] : nil }
}

private extension SubtitleBoundaryMLPModel {
    enum Activation: Equatable, Sendable {
        case relu
        case sigmoid
    }

    struct Layer: Sendable {
        let weights: [[Double]]
        let bias: [Double]
        let activation: Activation

        var outputCount: Int { weights.count }

        func output(for input: [Double]) -> [Double] {
            zip(weights, bias).map { row, bias in
                let value = zip(row, input).reduce(bias) { partial, pair in
                    partial + (pair.0 * pair.1)
                }
                switch activation {
                case .relu:
                    return max(0, value)
                case .sigmoid:
                    if value >= 0 {
                        return 1 / (1 + exp(-value))
                    }
                    let exponential = exp(value)
                    return exponential / (1 + exponential)
                }
            }
        }
    }

    struct Artifact: Decodable {
        let schema: String
        let modelID: String
        let modelVersion: String
        let purpose: String
        let timingDomain: String
        let offline: Bool
        let codeLicense: String
        let modelLicense: String
        let featureNames: [String]
        let normalization: NormalizationArtifact
        let layers: [LayerArtifact]
        let confidence: Double
        let training: TrainingArtifact
        let validation: ValidationArtifact

        enum CodingKeys: String, CodingKey {
            case schema, purpose, offline, normalization, layers, confidence, training, validation
            case modelID = "model_id"
            case modelVersion = "model_version"
            case timingDomain = "timing_domain"
            case codeLicense = "code_license"
            case modelLicense = "model_license"
            case featureNames = "feature_names"
        }
    }

    struct NormalizationArtifact: Decodable {
        let mean: [Double]
        let scale: [Double]
    }

    struct LayerArtifact: Decodable {
        let activation: String
        let weights: [[Double]]
        let bias: [Double]
    }

    struct TrainingArtifact: Decodable {
        let sourceRevision: String
        let exampleCount: Int
        let splitMediaCount: [String: Int]
        let splitExampleCount: [String: Int]

        enum CodingKeys: String, CodingKey {
            case sourceRevision = "source_revision"
            case exampleCount = "example_count"
            case splitMediaCount = "split_media_count"
            case splitExampleCount = "split_example_count"
        }
    }

    struct ValidationArtifact: Decodable {
        let modelTestMAERatio: Double
        let modelTestMAEFrames: Double
        let ratioBaselineMAE: Double
        let ratioBaselineMAEFrames: Double
        let medianBaselineMAE: Double
        let medianBaselineMAEFrames: Double
        let validationMAERatio: Double
        let validationMedianBaselineMAE: Double
        let validationMAEFrames: Double
        let validationMedianBaselineMAEFrames: Double
        let promotionEligible: Bool

        enum CodingKeys: String, CodingKey {
            case modelTestMAERatio = "model_test_mae_ratio"
            case modelTestMAEFrames = "model_test_mae_frames"
            case ratioBaselineMAE = "ratio_30_70_test_mae_ratio"
            case ratioBaselineMAEFrames = "ratio_30_70_test_mae_frames"
            case medianBaselineMAE = "training_median_test_mae_ratio"
            case medianBaselineMAEFrames = "training_median_test_mae_frames"
            case validationMAERatio = "validation_mae_ratio"
            case validationMedianBaselineMAE = "training_median_validation_mae_ratio"
            case validationMAEFrames = "validation_mae_frames"
            case validationMedianBaselineMAEFrames = "training_median_validation_mae_frames"
            case promotionEligible = "promotion_eligible"
        }
    }
}
