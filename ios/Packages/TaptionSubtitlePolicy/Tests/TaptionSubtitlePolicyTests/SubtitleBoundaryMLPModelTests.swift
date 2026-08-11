import Foundation
import Testing
@testable import TaptionSubtitlePolicy

@Suite struct SubtitleBoundaryMLPModelTests {
    @Test func featureVectorMatchesTheOfflineTrainingContract() {
        let features = SubtitleBoundaryMLPModel.featureVector(
            for: SubtitleBoundaryMLPInput(
                leftEndFrame: 30,
                rightStartFrame: 42,
                sourceFPS: 30,
                leftDurationFrames: 90,
                rightDurationFrames: 60,
                leftText: " 끝? ",
                rightText: "- 시작"
            )
        )

        #expect(features.count == SubtitleBoundaryMLPModel.featureNames.count)
        #expect(abs(features[0] - 0.4) < 0.000_001)
        #expect(features[1] == 3)
        #expect(features[2] == 2)
        #expect(features[3] == 2)
        #expect(features[4] == 3)
        #expect(Array(features[7...]) == [1, 0, 1])
    }

    @Test func promotedArtifactExecutesRealDenseSigmoidInference() throws {
        let model = try SubtitleBoundaryMLPModel.decode(
            data: fixtureArtifact(terminalBias: 0, promoted: true)
        )
        let output = try model.prediction(
            for: SubtitleBoundaryMLPInput(
                leftEndFrame: 30,
                rightStartFrame: 42,
                sourceFPS: 30,
                leftDurationFrames: 90,
                rightDurationFrames: 60,
                leftText: "왼쪽",
                rightText: "오른쪽"
            )
        )

        #expect(output.predictedRatio == 0.5)
        #expect(output.boundaryFrame == 36)
        #expect(output.confidence == 0.8)
        #expect(model.artifactSHA256.count == 64)
    }

    @Test func unpromotedArtifactFailsClosed() {
        #expect(throws: SubtitleBoundaryMLPModelError.invalidContract("metadata")) {
            try SubtitleBoundaryMLPModel.decode(
                data: fixtureArtifact(terminalBias: 0, promoted: false)
            )
        }
    }

    @Test func bundledPromotedArtifactRunsTheTrainedNetwork() throws {
        let model = try SubtitleBoundaryMLPModel.bundled()
        let output = try model.prediction(
            for: SubtitleBoundaryMLPInput(
                leftEndFrame: 30,
                rightStartFrame: 45,
                sourceFPS: 30,
                leftDurationFrames: 90,
                rightDurationFrames: 60,
                leftText: "왼쪽 문장",
                rightText: "오른쪽 문장"
            )
        )

        #expect(model.modelVersion == "1.0.0")
        #expect(
            model.artifactSHA256
                == SubtitleBoundaryMLPModel.bundledArtifactSHA256
        )
        #expect(model.trainingExampleCount == 4_933)
        #expect(model.testMediaCount == 8)
        #expect(model.testExampleCount == 866)
        #expect(model.testMAEFrames == 3)
        #expect(model.testMAEFrames < model.ratioBaselineMAEFrames)
        #expect(model.testMAEFrames < model.medianBaselineMAEFrames)
        #expect(abs(output.predictedRatio - 0.619_375_026_6) < 0.000_000_001)
        #expect(output.boundaryFrame == 39)
    }

    private func fixtureArtifact(terminalBias: Double, promoted: Bool) -> Data {
        let featureCount = SubtitleBoundaryMLPModel.featureNames.count
        let value: [String: Any] = [
            "schema": SubtitleBoundaryMLPModel.schema,
            "model_id": SubtitleBoundaryMLPModel.modelID,
            "model_version": "fixture",
            "purpose": SubtitleBoundaryMLPModel.purpose,
            "timing_domain": SubtitleBoundaryMLPModel.timingDomain,
            "offline": true,
            "code_license": "taption-proprietary",
            "model_license": "taption-proprietary",
            "feature_names": SubtitleBoundaryMLPModel.featureNames,
            "normalization": [
                "mean": Array(repeating: 0.0, count: featureCount),
                "scale": Array(repeating: 1.0, count: featureCount)
            ],
            "layers": [
                [
                    "activation": "relu",
                    "weights": Array(
                        repeating: Array(repeating: 0.0, count: featureCount),
                        count: 32
                    ),
                    "bias": Array(repeating: 0.0, count: 32)
                ],
                [
                    "activation": "relu",
                    "weights": Array(
                        repeating: Array(repeating: 0.0, count: 32),
                        count: 16
                    ),
                    "bias": Array(repeating: 0.0, count: 16)
                ],
                [
                    "activation": "relu",
                    "weights": Array(
                        repeating: Array(repeating: 0.0, count: 16),
                        count: 8
                    ),
                    "bias": Array(repeating: 0.0, count: 8)
                ],
                [
                    "activation": "sigmoid",
                    "weights": [Array(repeating: 0.0, count: 8)],
                    "bias": [terminalBias]
                ]
            ],
            "confidence": 0.8,
            "training": [
                "source_revision": String(repeating: "a", count: 64),
                "example_count": 1_000,
                "split_media_count": ["train": 14, "validation": 3, "test": 3],
                "split_example_count": ["train": 700, "validation": 150, "test": 150]
            ],
            "validation": [
                "model_test_mae_ratio": 0.1,
                "model_test_mae_frames": 2.0,
                "ratio_30_70_test_mae_ratio": 0.3,
                "ratio_30_70_test_mae_frames": 6.0,
                "training_median_test_mae_ratio": 0.2,
                "training_median_test_mae_frames": 4.0,
                "validation_mae_ratio": 0.1,
                "training_median_validation_mae_ratio": 0.2,
                "validation_mae_frames": 2.0,
                "training_median_validation_mae_frames": 4.0,
                "promotion_eligible": promoted
            ]
        ]
        return try! JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])
    }
}
