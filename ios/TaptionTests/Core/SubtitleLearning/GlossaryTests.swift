import Foundation
import Testing
@testable import Taption

/// Q6 — glossary store + translation-stage post-processing. Device-free coverage of
/// the term model, the collection (rules / import-export / merge), the persistence
/// store, and the subtitle applier.
struct GlossaryTests {
    private func makeTempDir() -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("glossary-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    // MARK: - Term rules

    @Test func termLowersAliasesToCanonicalTranslation() {
        let term = GlossaryTerm(
            source: "AI",
            translation: "인공지능",
            aliases: ["에이아이", "AI", " 인공 지능 ", "인공지능"], // trims; drops == translation
            targetLanguage: "kor"
        )
        let rules = term.correctionRules()
        #expect(rules.count == 3)
        #expect(rules.allSatisfy { $0.to == "인공지능" })
        #expect(rules.allSatisfy { $0.match == .word && $0.scopeLanguage == "kor" })
        #expect(Set(rules.map(\.from)) == ["에이아이", "AI", "인공 지능"])
    }

    @Test func termWithBlankTranslationYieldsNoRules() {
        let term = GlossaryTerm(source: "x", translation: "   ", aliases: ["y"])
        #expect(term.correctionRules().isEmpty)
    }

    @Test func disabledTermDoesNotApply() {
        let term = GlossaryTerm(source: "AI", translation: "인공지능", aliases: ["에이아이"], enabled: false)
        #expect(!term.applies(toLanguage: "kor"))
    }

    // MARK: - Collection

    @Test func collectionOrdersRulesLongestFromFirst() {
        let glossary = Glossary(terms: [
            GlossaryTerm(source: "a", translation: "X", aliases: ["ab"]),
            GlossaryTerm(source: "b", translation: "Y", aliases: ["abcd"]),
            GlossaryTerm(source: "c", translation: "Z", aliases: ["abc"])
        ])
        let froms = glossary.correctionRules(forLanguage: nil).map(\.from)
        #expect(froms == ["abcd", "abc", "ab"])
    }

    @Test func collectionFiltersByTargetLanguage() {
        let glossary = Glossary(terms: [
            GlossaryTerm(source: "AI", translation: "인공지능", aliases: ["에이아이"], targetLanguage: "kor"),
            GlossaryTerm(source: "AI", translation: "AI", aliases: ["artificial intelligence"], targetLanguage: "eng")
        ])
        #expect(glossary.applicableTerms(forLanguage: "kor").count == 1)
        #expect(glossary.correctionRules(forLanguage: "kor").first?.from == "에이아이")
    }

    @Test func importExportRoundTripsAndValidatesSchema() throws {
        let glossary = Glossary(
            glossaryVersion: "2.1.0",
            targetLanguage: "kor",
            terms: [GlossaryTerm(source: "AI", translation: "인공지능", aliases: ["에이아이"])]
        )
        let data = try glossary.exportedJSON()
        let restored = try Glossary.imported(from: data)
        // `id` is runtime-only (regenerated on decode, like WordCorrectionRule), so
        // compare content rather than full Equatable.
        #expect(restored.schemaVersion == glossary.schemaVersion)
        #expect(restored.glossaryVersion == glossary.glossaryVersion)
        #expect(restored.targetLanguage == glossary.targetLanguage)
        #expect(restored.terms.map(\.contentKey) == glossary.terms.map(\.contentKey))
        #expect(restored.terms.map(\.aliases) == glossary.terms.map(\.aliases))

        // Unknown schema fails closed.
        var bad = glossary
        bad.schemaVersion = "taption.glossary.v999"
        let badData = try bad.exportedJSON()
        #expect(throws: GlossaryError.self) { try Glossary.imported(from: badData) }
    }

    @Test func mergeKeepsLocalTermOnContentCollision() {
        let local = Glossary(terms: [
            GlossaryTerm(source: "AI", translation: "인공지능", aliases: ["에이아이"], targetLanguage: "kor")
        ])
        let incoming = Glossary(terms: [
            // Same contentKey (kor|AI|인공지능) — must NOT overwrite; different alias set.
            GlossaryTerm(source: "AI", translation: "인공지능", aliases: ["AI"], targetLanguage: "kor"),
            GlossaryTerm(source: "GPU", translation: "그래픽카드", aliases: ["지피유"], targetLanguage: "kor")
        ])
        let merged = local.merging(incoming)
        #expect(merged.terms.count == 2)
        let ai = merged.terms.first { $0.source == "AI" }
        #expect(ai?.aliases == ["에이아이"]) // local kept
    }

    // MARK: - Store

    @Test func storeFailsOpenAndRoundTrips() throws {
        let dir = makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = GlossaryStore(directory: dir)

        // Missing file → empty.
        #expect(store.load().terms.isEmpty)

        let glossary = Glossary(terms: [GlossaryTerm(source: "AI", translation: "인공지능", aliases: ["에이아이"])])
        try store.save(glossary)
        let loaded = store.load()
        #expect(loaded.terms.map(\.contentKey) == glossary.terms.map(\.contentKey))
        #expect(loaded.terms.first?.aliases == ["에이아이"])

        // Corrupt file → empty (fail-open).
        try Data("not json".utf8).write(to: dir.appendingPathComponent(GlossaryStore.fileName))
        #expect(store.load().terms.isEmpty)
    }

    @Test func storeImportMergingPersists() throws {
        let dir = makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = GlossaryStore(directory: dir)
        try store.save(Glossary(terms: [GlossaryTerm(source: "AI", translation: "인공지능", aliases: ["에이아이"])]))

        let incoming = Glossary(terms: [GlossaryTerm(source: "GPU", translation: "그래픽카드", aliases: ["지피유"])])
        let merged = try store.importMerging(from: incoming.exportedJSON())
        #expect(merged.terms.count == 2)
        #expect(store.load().terms.count == 2)
    }

    // MARK: - Applier

    @Test func applierNormalizesAliasesAcrossSegments() {
        let glossary = Glossary(terms: [
            GlossaryTerm(source: "AI", translation: "인공지능", aliases: ["에이아이", "에이 아이"], targetLanguage: "kor")
        ])
        let segments = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "에이아이 시대"),
            SubtitleSegment(index: 2, start: 1, end: 2, text: "이미 인공지능 입니다"), // already canonical
            SubtitleSegment(index: 3, start: 2, end: 3, text: "gap", isGap: true)
        ]
        let outcome = GlossarySubtitleApplier.apply(glossary, to: segments, language: "kor")
        #expect(outcome.didChange)
        #expect(outcome.segments[0].text == "인공지능 시대")
        #expect(outcome.changedSegmentIDs == [segments[0].id])
        #expect(outcome.totalReplacements == 1)
        // Gap row untouched.
        #expect(outcome.segments[2].text == "gap")
    }

    @Test func applierIsNoOpWithoutApplicableTerms() {
        let glossary = Glossary(terms: [
            GlossaryTerm(source: "AI", translation: "인공지능", aliases: ["에이아이"], targetLanguage: "eng")
        ])
        let segments = [SubtitleSegment(index: 1, start: 0, end: 1, text: "에이아이")]
        let outcome = GlossarySubtitleApplier.apply(glossary, to: segments, language: "kor")
        #expect(!outcome.didChange)
        #expect(outcome.segments == segments)
    }
}
