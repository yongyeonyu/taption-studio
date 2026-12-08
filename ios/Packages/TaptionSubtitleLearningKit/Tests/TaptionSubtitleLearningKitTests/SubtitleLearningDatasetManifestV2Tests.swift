import Foundation
import Testing
@testable import TaptionSubtitleLearningKit

struct SubtitleLearningDatasetManifestV2Tests {
    private static let projectID = SubtitleLearningEditPair.hashedProjectID(
        projectID: UUID(), salt: Data((0 ..< 16).map { _ in UInt8.random(in: 0 ... 255) })
    )!

    private func pair(
        _ source: String, _ index: Int, raw: String, target: String,
        editCount: Int = 1, undoCount: Int = 0, reverted: Bool = false,
        reviewState: SubtitleLearningNoiseFilter.ReviewState = .reviewed
    ) -> SubtitleLearningEditPair {
        SubtitleLearningEditPair(
            sourceID: source, rawText: raw, targetText: target,
            startFrame: index * 90, endFrame: index * 90 + 60,
            projectID: Self.projectID, language: "ko-KR",
            sttEngine: .whisper, sttModelVersion: "test-model",
            avgLogprob: -0.25,
            rawWords: [.init(text: "가", start: 0, end: 0.4, prob: 0.9)],
            editCount: editCount, undoCount: undoCount, reverted: reverted,
            reviewState: reviewState, editSessionSeconds: 40
        )
    }

    private func pairs() -> [SubtitleLearningEditPair] {
        ["clip-a", "clip-b", "clip-c"].flatMap { source in
            [
                pair(source, 0, raw: "오늘 날시가 참 좋네요", target: "오늘 날씨가 참 좋네요"),
                pair(source, 1, raw: "내일 다시 만나요", target: "내일 다시 만납시다"),
                pair(source, 2, raw: "오늘 회의", target: "내일은 전부 쉽니다"),
                pair(source, 3, raw: "점심은 김치찌개", target: "점심은 김치찌개", undoCount: 1, reverted: true)
            ]
        }
    }

    @Test func excludedPairsAreKeptButNeverEnterATrainingSplit() throws {
        let manifest = SubtitleLearningDatasetManifestV2(language: "kor", sourceRevision: 1, pairs: pairs())
        try manifest.validate()
        #expect(manifest.schemaVersion == "taption.subtitle_learning_dataset.v2")
        #expect(manifest.examples.count == 12)
        #expect(manifest.rejectedExampleCount == 6)
        #expect(manifest.trainableExamples.count == 6)
        #expect(Set(manifest.examples.filter { $0.split == .rejected }.compactMap(\.rejectReason))
            == ["rewrite", "reverted"])
        #expect(manifest.trainableExamples.allSatisfy { $0.rejectReason == nil })
        // Whole sources stay in one split.
        let splits = Dictionary(grouping: manifest.trainableExamples, by: \.sourceID)
            .mapValues { Set($0.map(\.split)) }
        #expect(splits.values.allSatisfy { $0.count == 1 })
        #expect(Set(splits.values.flatMap { $0 }) == [.train, .validation, .test])
    }

    @Test func editMetricsAreDerivedFromTheText() {
        let item = pair("clip-a", 0, raw: "오늘 날시가 참 좋네요", target: "오늘 날씨가 참 좋네요")
        #expect(item.editDistance == 1)
        #expect(item.editRatio == 1.0 / 12.0)
    }

    @Test func roundTripKeepsTheDigestAndTheFixedFieldNames() throws {
        let manifest = SubtitleLearningDatasetManifestV2(
            language: "kor", sourceRevision: 2, pairs: pairs(), mediaFPS: 29.97
        )
        let data = try JSONEncoder().encode(manifest)
        let decoded = try JSONDecoder().decode(SubtitleLearningDatasetManifestV2.self, from: data)
        #expect(decoded == manifest)
        try decoded.validate()
        let object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let first = try #require((object["examples"] as? [[String: Any]])?.first)
        for name in [
            "pairID", "projectID", "language", "sttEngine", "sttModelVersion", "avgLogprob",
            "rawWords", "editCount", "undoCount", "reverted", "editDistance", "editRatio",
            "glossaryHits", "reviewState"
        ] {
            #expect(first[name] != nil, "field \(name)")
        }
    }

    @Test func aStoredFileCannotMoveAnExcludedPairIntoTraining() throws {
        let manifest = SubtitleLearningDatasetManifestV2(language: "kor", sourceRevision: 1, pairs: pairs())
        var object = try #require(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(manifest)) as? [String: Any]
        )
        var examples = try #require(object["examples"] as? [[String: Any]])
        let index = try #require(examples.firstIndex { $0["rejectReason"] as? String == "rewrite" })
        let sourceID = examples[index]["sourceID"] as? String
        let sibling = try #require(examples.first {
            $0["sourceID"] as? String == sourceID && $0["split"] as? String != "rejected"
        })
        examples[index]["split"] = sibling["split"]
        examples[index]["rejectReason"] = nil
        object["examples"] = examples
        object["rejectedExampleCount"] = 5
        let tampered = try JSONDecoder().decode(
            SubtitleLearningDatasetManifestV2.self, from: JSONSerialization.data(withJSONObject: object)
        )
        #expect(throws: SubtitleLearningDatasetV2ValidationError.excludedPairInTrainingSplit) {
            try tampered.validate()
        }
    }

    @Test func changedTextFailsValidation() throws {
        let manifest = SubtitleLearningDatasetManifestV2(language: "kor", sourceRevision: 1, pairs: pairs())
        var object = try #require(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(manifest)) as? [String: Any]
        )
        var examples = try #require(object["examples"] as? [[String: Any]])
        let index = try #require(examples.firstIndex { $0["split"] as? String != "rejected" })
        examples[index]["speakerTag"] = "S9"
        object["examples"] = examples
        let tampered = try JSONDecoder().decode(
            SubtitleLearningDatasetManifestV2.self, from: JSONSerialization.data(withJSONObject: object)
        )
        #expect(throws: SubtitleLearningDatasetV2ValidationError.digestMismatch) { try tampered.validate() }
    }

    @Test func projectIdentifierIsHashedWithASalt() throws {
        let project = UUID()
        let salt = Data((0 ..< 32).map { _ in UInt8.random(in: 0 ... 255) })
        let other = Data((0 ..< 32).map { _ in UInt8.random(in: 0 ... 255) })
        let hashed = try #require(SubtitleLearningEditPair.hashedProjectID(projectID: project, salt: salt))
        #expect(hashed.count == 64)
        #expect(!hashed.contains(project.uuidString.lowercased().prefix(8)))
        #expect(hashed == SubtitleLearningEditPair.hashedProjectID(projectID: project, salt: salt))
        #expect(hashed != SubtitleLearningEditPair.hashedProjectID(projectID: project, salt: other))
        #expect(SubtitleLearningEditPair.hashedProjectID(projectID: project, salt: Data(count: 8)) == nil)
    }

    /// The fixture's digest was computed by the Mac trainer's canonical form.
    /// Validating it here proves both sides hash the same bytes.
    @Test func digestMatchesTheMacTrainerFixture() throws {
        let url = try #require(Bundle.module.url(forResource: "dataset_v2_parity_v1", withExtension: "json"))
        let manifest = try JSONDecoder().decode(
            SubtitleLearningDatasetManifestV2.self, from: Data(contentsOf: url)
        )
        try manifest.validate()
        #expect(manifest.examples.count == 12)
        #expect(manifest.rejectedExampleCount == 3)
        #expect(manifest.mediaFPS == 29.97)
    }

    @Test func schemaV1ExportIsUnchanged() {
        #expect(SubtitleLearningDatasetManifest.schema == "taption.subtitle_learning_dataset.v1")
    }
}
