import Foundation
import Testing
@testable import Taption

struct WordCorrectionNoteStoreTests {
    private func tempDirectory() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("wc-store-\(UUID().uuidString)", isDirectory: true)
    }

    @Test func loadReturnsEmptyNoteWhenMissing() {
        let store = WordCorrectionNoteStore(directory: tempDirectory())
        #expect(store.load().rules.isEmpty)
    }

    @Test func saveThenLoadRoundTrips() throws {
        let store = WordCorrectionNoteStore(directory: tempDirectory())
        let note = WordCorrectionNote(source: "user", rules: [
            WordCorrectionRule(from: "teh", to: "the", match: .word)
        ])
        try store.save(note)
        #expect(store.load().rules.map(\.contentKey) == note.rules.map(\.contentKey))
    }

    @Test func importMergingKeepsLocalOnCollisionAndPersists() throws {
        let dir = tempDirectory()
        let store = WordCorrectionNoteStore(directory: dir)
        try store.save(WordCorrectionNote(source: "user", rules: [
            WordCorrectionRule(from: "teh", to: "the", match: .word)
        ]))
        let incoming = WordCorrectionNote(source: "owner", rules: [
            WordCorrectionRule(from: "teh", to: "THE", match: .word),
            WordCorrectionRule(from: "dus", to: "does", match: .word)
        ])
        let merged = try store.importMerging(from: try incoming.exportedJSON())
        #expect(merged.rules.count == 2)
        // Persisted result matches the returned merge.
        #expect(WordCorrectionNoteStore(directory: dir).load().rules.count == 2)
        #expect(merged.rules.first(where: { $0.from == "teh" })?.to == "the")
    }

    @Test func loadFailsOpenOnCorruptFile() throws {
        let dir = tempDirectory()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: dir.appendingPathComponent(WordCorrectionNoteStore.fileName))
        #expect(WordCorrectionNoteStore(directory: dir).load().rules.isEmpty)
    }
}

struct WordCorrectionSubtitleApplierTests {
    @Test func appliesToTextOnlyAndPreservesTimingAndGaps() {
        let segments = [
            SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "teh cat"),
            SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "", isGap: true),
            SubtitleSegment(index: 3, start: 3.0, end: 4.0, text: "no change")
        ]
        let note = WordCorrectionNote(rules: [
            WordCorrectionRule(from: "teh", to: "the", match: .word),
            WordCorrectionRule(from: "cat", to: "dog", match: .word)
        ])
        let outcome = WordCorrectionSubtitleApplier.apply(note, to: segments, language: nil)
        #expect(outcome.segments[0].text == "the dog")
        #expect(outcome.segments[0].start == 1.0 && outcome.segments[0].end == 2.0)
        #expect(outcome.segments[1].isGap && outcome.segments[1].text == "")
        #expect(outcome.segments[2].text == "no change")
        #expect(outcome.changedSegmentIDs == [segments[0].id])
        #expect(outcome.totalCorrections == 2)
    }

    @Test func emptyNoteIsANoOp() {
        let segments = [SubtitleSegment(index: 1, start: 0, end: 1, text: "hi")]
        let outcome = WordCorrectionSubtitleApplier.apply(WordCorrectionNote(), to: segments, language: nil)
        #expect(!outcome.didChange)
        #expect(outcome.segments == segments)
    }
}
