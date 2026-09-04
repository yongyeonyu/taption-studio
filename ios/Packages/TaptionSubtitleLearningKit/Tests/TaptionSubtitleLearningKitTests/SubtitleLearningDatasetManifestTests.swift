import Foundation
import Testing
@testable import TaptionSubtitleLearningKit

struct SubtitleLearningDatasetManifestTests {
    private let datasetID = UUID(uuidString: "A2E6A7CF-7A59-4EB5-8C40-9A0E8470B7D2")!

    @Test func sourceDisjointSplitNeverLeaksOneVideoAcrossPartitions() throws {
        let input = ["video-a", "video-a", "video-b", "video-c"].enumerated().map { index, sourceID in
            SubtitleLearningDatasetExample(
                sourceID: sourceID,
                rawText: "raw \(index)",
                targetText: "target \(index)",
                startFrame: index * 10,
                endFrame: index * 10 + 9
            )
        }
        let split = SubtitleLearningDatasetManifest.sourceDisjointExamples(input)
        let grouped = Dictionary(grouping: split, by: \.sourceID)
        #expect(grouped.values.allSatisfy { Set($0.map(\.split)).count == 1 })

        let manifest = SubtitleLearningDatasetManifest(
            language: "eng",
            sourceRevision: 1,
            examples: split,
            sourceKind: .files,
            mediaFPS: 29.97
        )
        try manifest.validate()
    }

    @Test func weakGroundTruthMustRemainRejected() {
        let weak = SubtitleLearningDatasetExample(
            sourceID: "video-a",
            rawText: "machine transcript",
            targetText: "machine transcript",
            startFrame: 0,
            endFrame: 10,
            groundTruth: .weak,
            split: .train
        )
        let manifest = SubtitleLearningDatasetManifest(
            language: "eng",
            sourceRevision: 1,
            examples: [weak]
        )
        #expect(throws: SubtitleLearningDatasetValidationError.weakGroundTruthInTrainingSplit) {
            try manifest.validate()
        }
    }

    private func examples() -> [SubtitleLearningDatasetExample] {
        [
            SubtitleLearningDatasetExample(
                id: UUID(uuidString: "E4E1F0D5-6F79-49B2-8DBA-8D0D4E6A1C00")!,
                rawText: "hello",
                targetText: "안녕하세요",
                startFrame: 0,
                endFrame: 24
            ),
            SubtitleLearningDatasetExample(
                id: UUID(uuidString: "E4E1F0D5-6F79-49B2-8DBA-8D0D4E6A1C01")!,
                rawText: "world",
                targetText: "세계",
                startFrame: 25,
                endFrame: 48
            )
        ]
    }

    @Test func manifestDigestIsDeterministicAndRoundTrips() throws {
        let manifest = SubtitleLearningDatasetManifest(
            datasetID: datasetID,
            language: "kor",
            sourceRevision: 7,
            examples: examples()
        )
        try manifest.validate()

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(manifest)
        let decoded = try JSONDecoder().decode(
            SubtitleLearningDatasetManifest.self,
            from: data
        )
        #expect(decoded == manifest)
        #expect(decoded.isValid)
        #expect(manifest.manifestDigest.count == 64)
    }

    @Test func originalCueFramesRoundTripAndSourcesHaveIndependentOrder() throws {
        let input = [
            SubtitleLearningDatasetExample(
                sourceID: "source-a",
                rawText: "a1",
                targetText: "A1",
                startFrame: 100,
                endFrame: 109,
                originalStartFrame: 90,
                originalEndFrame: 99
            ),
            SubtitleLearningDatasetExample(
                sourceID: "source-b",
                rawText: "b1",
                targetText: "B1",
                startFrame: 0,
                endFrame: 9
            ),
            SubtitleLearningDatasetExample(
                sourceID: "source-a",
                rawText: "a2",
                targetText: "A2",
                startFrame: 110,
                endFrame: 119,
                originalStartFrame: 105,
                originalEndFrame: 109
            )
        ]
        let manifest = SubtitleLearningDatasetManifest(
            datasetID: datasetID,
            language: "kor",
            sourceRevision: 8,
            examples: input
        )
        try manifest.validate()

        let data = try JSONEncoder().encode(manifest)
        let decoded = try JSONDecoder().decode(
            SubtitleLearningDatasetManifest.self,
            from: data
        )
        #expect(decoded == manifest)
        #expect(decoded.examples[0].originalStartFrame == 90)

        let splitExamples = SubtitleLearningDatasetManifest.sourceDisjointExamples([
            input[0], input[2],
            SubtitleLearningDatasetExample(
                sourceID: "source-c",
                rawText: "c1",
                targetText: "C1",
                startFrame: 0,
                endFrame: 9
            )
        ])
        let grouped = Dictionary(grouping: splitExamples, by: \.sourceID)
        #expect(grouped.values.allSatisfy { Set($0.map(\.split)).count == 1 })
        try SubtitleLearningDatasetManifest(
            datasetID: datasetID,
            language: "kor",
            sourceRevision: 8,
            examples: splitExamples
        ).validate()
    }

    @Test func originalCueFrameRangeRequiresBothOrderedValues() {
        let example = SubtitleLearningDatasetExample(
            sourceID: "source-a",
            rawText: "raw",
            targetText: "target",
            startFrame: 0,
            endFrame: 10,
            originalStartFrame: 5
        )
        let manifest = SubtitleLearningDatasetManifest(
            language: "eng",
            sourceRevision: 0,
            examples: [example]
        )
        #expect(throws: SubtitleLearningDatasetValidationError.invalidOriginalFrameRange) {
            try manifest.validate()
        }
    }

    @Test func changedExampleFailsDigestValidation() {
        let manifest = SubtitleLearningDatasetManifest(
            datasetID: datasetID,
            language: "kor",
            sourceRevision: 7,
            examples: examples()
        )
        var changed = examples()
        changed[0] = SubtitleLearningDatasetExample(
            id: changed[0].id,
            rawText: "changed",
            targetText: changed[0].targetText,
            startFrame: changed[0].startFrame,
            endFrame: changed[0].endFrame
        )
        let tampered = SubtitleLearningDatasetManifest(
            datasetID: manifest.datasetID,
            language: manifest.language,
            sourceRevision: manifest.sourceRevision,
            examples: changed,
            manifestDigest: manifest.manifestDigest
        )
        #expect(throws: SubtitleLearningDatasetValidationError.digestMismatch) {
            try tampered.validate()
        }
    }

    @Test func duplicateIDsAndInvertedFramesAreRejected() {
        let first = examples()[0]
        let duplicate = SubtitleLearningDatasetManifest(
            datasetID: datasetID,
            language: "kor",
            sourceRevision: 0,
            examples: [first, first]
        )
        #expect(throws: SubtitleLearningDatasetValidationError.duplicateExampleID) {
            try duplicate.validate()
        }

        let inverted = SubtitleLearningDatasetManifest(
            datasetID: datasetID,
            language: "kor",
            sourceRevision: 0,
            examples: [
                SubtitleLearningDatasetExample(
                    rawText: "raw",
                    targetText: "target",
                    startFrame: 10,
                    endFrame: 9
                )
            ]
        )
        #expect(throws: SubtitleLearningDatasetValidationError.invalidFrameRange) {
            try inverted.validate()
        }
    }
}
