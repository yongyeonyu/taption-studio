import Foundation
import TaptionSubtitlePolicy
import Testing
@testable import Taption

@Suite struct WhisperSubtitleLearningPolicyParityTests {
    private final class FixtureBundleToken {}

    private struct GapBridgeFixture: Decodable {
        let profileID: String
        let cases: [Case]

        enum CodingKeys: String, CodingKey {
            case profileID = "profile_id"
            case cases
        }

        struct Case: Decodable {
            let id: String
            let rows: [Row]
            let expectedEnds: [TimeInterval]

            enum CodingKeys: String, CodingKey {
                case id, rows
                case expectedEnds = "expected_ends"
            }
        }

        struct Row: Decodable {
            let scope: String
            let cut: String?
            let start: TimeInterval
            let end: TimeInterval
            let text: String
        }
    }

    private struct PackagingFixture: Decodable {
        let profileID: String
        let cases: [Case]

        enum CodingKeys: String, CodingKey {
            case profileID = "profile_id"
            case cases
        }

        struct Case: Decodable {
            let id: String
            let rows: [Row]
            let expectedTexts: [String]

            enum CodingKeys: String, CodingKey {
                case id, rows
                case expectedTexts = "expected_texts"
            }
        }

        struct Row: Decodable {
            let scope: String
            let cut: String?
            let speaker: String?
            let start: TimeInterval
            let end: TimeInterval
            let text: String
        }
    }

    @Test func generatedLibraryIdentityAndProfileValuesMatchSharedSource() {
        #expect(SubtitleLearningPolicyLibrary.isValid)
        #expect(SubtitleLearningPolicyLibrary.libraryVersion == "01.02.00")
        #expect(SubtitleLearningPolicyLibrary.schema == "aiss_taption.language_policy_manifest.v1")
        #expect(SubtitleLearningPolicyLibrary.profileID == "kor_lora+kor_dl")
        #expect(SubtitleLearningPolicyLibrary.sourceSHA256 == "efbcab2136e186e93e9384fbd2c1eee4a58b45d46b0c9b7a2c3f3071bd7b02ad")
        #expect(SubtitleLearningPolicyLibrary.learnedTargetCompactChars == 18)
        #expect(SubtitleLearningPolicyLibrary.hardMaxCompactChars == 26)
        #expect(SubtitleLearningPolicyLibrary.hardMaxDurationSec == 3.2)
        #expect(SubtitleLearningPolicyLibrary.maximumGapBridgeSec == 5.0)
        #expect(SubtitleLearningPolicyLibrary.highestTimingPriority == "cut_exact")
        #expect(SubtitleLearningPolicyLibrary.timingPriorityOrder == [
            "cut_exact",
            "source_stt_start",
            "source_stt_end",
            "line_break_and_split",
            "gap_bridge"
        ])
        #expect(SubtitleLearningPolicyLibrary.forbidsGapBridgeAcrossExactCut)
        #expect(SubtitleLearningPolicyLibrary.learningBatchReady)
        #expect(SubtitleLearningPolicyLibrary.isReleaseEligible)
    }

    @Test func bundledLanguageRegistryMatchesGeneratedLibraryHash() throws {
        let bundle = try LanguagePolicyBundle.bundled()

        #expect(bundle.manifest.bundleSHA256 == SubtitleLearningPolicyLibrary.sourceSHA256)
        #expect(bundle.resolve(languageTag: "ko-KR").profileID == SubtitleLearningPolicyLibrary.profileID)
        #expect(bundle.resolve(languageTag: "en-US").profileID == "generic_policy")
    }

    @Test func swiftGapBridgeMatchesSharedJSONFixture() throws {
        let url = try #require(fixtureURL(named: "gap_bridge_cases"))
        let fixture = try JSONDecoder().decode(GapBridgeFixture.self, from: Data(contentsOf: url))
        #expect(fixture.profileID == SubtitleLearningPolicyLibrary.profileID)

        for fixtureCase in fixture.cases {
            let scopeIDs = stableIDs(for: fixtureCase.rows.map(\.scope))
            let cutIDs = stableIDs(for: fixtureCase.rows.compactMap(\.cut))
            let jobID = UUID()
            let packets = fixtureCase.rows.enumerated().map { index, row in
                RecognitionDraftSubtitlePacket(
                    id: UUID(),
                    jobID: scopeIDs[row.scope] ?? jobID,
                    windowID: row.cut.flatMap { cutIDs[$0] },
                    start: row.start,
                    end: row.end,
                    text: row.text,
                    isStable: true,
                    sequence: index + 1
                )
            }

            let bridged = WhisperSubtitleGapBridgePolicy.bridgedDrafts(packets)

            #expect(bridged.map(\.end) == fixtureCase.expectedEnds, "fixture: \(fixtureCase.id)")
            #expect(bridged.map(\.text) == packets.map(\.text), "fixture: \(fixtureCase.id)")
            #expect(bridged.map(\.start) == packets.map(\.start), "fixture: \(fixtureCase.id)")
            #expect(bridged.map(\.id) == packets.map(\.id), "fixture: \(fixtureCase.id)")
            for index in bridged.indices.dropFirst() {
                #expect(bridged[index - 1].end <= bridged[index].start)
            }
        }
    }

    @Test func exactCutPreventsGapBridgeAndKeepsBothEdgesAuthoritative() {
        let jobID = UUID()
        let windowID = UUID()
        let rows = [
            RecognitionDraftSubtitlePacket(
                id: UUID(), jobID: jobID, windowID: windowID,
                start: 0, end: 5, text: "컷 전", isStable: true, sequence: 1
            ),
            RecognitionDraftSubtitlePacket(
                id: UUID(), jobID: jobID, windowID: windowID,
                start: 5.1, end: 10.1, text: "컷 후", isStable: true, sequence: 2
            )
        ]

        let withoutCut = WhisperSubtitleGapBridgePolicy.bridgedDrafts(rows)
        let withCut = WhisperSubtitleGapBridgePolicy.bridgedDrafts(rows, exactCutTimes: [5.0])

        #expect(withoutCut[0].end == 5.1)
        #expect(withCut.map(\.start) == rows.map(\.start))
        #expect(withCut.map(\.end) == rows.map(\.end))
        #expect(withCut.map(\.text) == rows.map(\.text))
    }

    @Test func autoCaptionPackagingPreservesTheAcousticGapForFinalBoundaryOwner() {
        let jobID = UUID()
        let windowID = UUID()
        let rows = [
            RecognitionDraftSubtitlePacket(
                id: UUID(), jobID: jobID, windowID: windowID,
                start: 0.2, end: 1.0, text: "앞 문장?", isStable: true, sequence: 1
            ),
            RecognitionDraftSubtitlePacket(
                id: UUID(), jobID: jobID, windowID: windowID,
                start: 1.01, end: 2.4, text: "뒤 문장", isStable: true, sequence: 2
            )
        ]

        let legacy = WhisperSubtitlePackagingPolicy.packagedDrafts(
            from: rows,
            extendsForReadability: false
        ).packets
        let autoCaption = WhisperSubtitlePackagingPolicy.packagedDrafts(
            from: rows,
            extendsForReadability: false,
            bridgesShortGapsBeforeFinalization: false
        ).packets

        #expect(legacy.count == 2)
        #expect(autoCaption.count == 2)
        #expect(legacy[0].end == legacy[1].start)
        #expect(autoCaption[0].end == 1.0)
        #expect(autoCaption[1].start == 1.01)
        #expect(autoCaption.map(\.text) == legacy.map(\.text))
        #expect(autoCaption.map(\.id) == legacy.map(\.id))
    }

    @Test func swiftLineBreakSplitAndMergeMatchSharedJSONFixture() throws {
        let url = try #require(fixtureURL(named: "packaging_cases"))
        let fixture = try JSONDecoder().decode(PackagingFixture.self, from: Data(contentsOf: url))
        #expect(fixture.profileID == SubtitleLearningPolicyLibrary.profileID)

        for fixtureCase in fixture.cases {
            let scopeIDs = stableIDs(for: fixtureCase.rows.map(\.scope))
            let cutIDs = stableIDs(for: fixtureCase.rows.compactMap(\.cut))
            let packets = fixtureCase.rows.enumerated().map { index, row in
                RecognitionDraftSubtitlePacket(
                    id: UUID(),
                    jobID: scopeIDs[row.scope]!,
                    windowID: row.cut.flatMap { cutIDs[$0] },
                    start: row.start,
                    end: row.end,
                    text: row.text,
                    speakerID: row.speaker,
                    isStable: true,
                    sequence: index + 1
                )
            }

            let packaged = WhisperSubtitlePackagingPolicy.sanitizedDrafts(
                from: packets,
                extendsForReadability: false
            )

            #expect(packaged.map(\.text) == fixtureCase.expectedTexts, "fixture: \(fixtureCase.id)")
            #expect(packaged.map(\.sequence) == packaged.map(\.sequence).sorted())
        }
    }

    private func fixtureURL(named name: String) -> URL? {
        let bundle = Bundle(for: FixtureBundleToken.self)
        return bundle.url(
            forResource: name,
            withExtension: "json",
            subdirectory: "Fixtures/SharedSubtitlePolicy"
        ) ?? bundle.url(forResource: name, withExtension: "json")
    }

    private func stableIDs(for values: [String]) -> [String: UUID] {
        let uniqueValues = Array(Set(values)).sorted()
        return Dictionary(uniqueKeysWithValues: uniqueValues.enumerated().map { index, value in
            let suffix = String(format: "%012x", index + 1)
            return (value, UUID(uuidString: "00000000-0000-0000-0000-\(suffix)")!)
        })
    }
}
