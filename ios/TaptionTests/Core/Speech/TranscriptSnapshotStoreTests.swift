import Foundation
import Testing
@testable import Taption

@Suite
@MainActor
struct TranscriptSnapshotStoreTests {
    @Test func replacePublishesOneNormalizedImmutableGeneration() throws {
        let word = provenance(purpose: "word_boundary", strategyID: "word-v1")
        let analysis = try #require(makeAnalysis(provenances: [word]))
        let store = TranscriptSnapshotStore()

        store.replace(analysis: analysis, provenances: [word, word])

        let first = store.snapshot
        #expect(first.generation == 1)
        #expect(first.analysis == analysis)
        #expect(first.provenances == [word])

        store.replace(analysis: analysis, provenances: [])

        #expect(store.snapshot.generation == 2)
        #expect(store.snapshot.analysis == analysis)
        #expect(store.snapshot.provenances.isEmpty)
        #expect(first.generation == 1)
        #expect(first.analysis == analysis)
        #expect(first.provenances == [word])
    }

    @Test func provenanceRegistrationPreservesOtherPurposesAndClearsAnalysisAtomically() throws {
        let word = provenance(purpose: "word_boundary", strategyID: "word-v1")
        let vad = provenance(purpose: "vad_silence_boundaries", strategyID: "vad-v1")
        let analysis = try #require(makeAnalysis(provenances: [word]))
        let store = TranscriptSnapshotStore()
        store.replace(analysis: analysis, provenances: [word])
        let generationBeforeRegistration = store.snapshot.generation

        store.registerProvenances([vad], clearingAnalysis: true)

        #expect(store.snapshot.generation == generationBeforeRegistration + 1)
        #expect(store.snapshot.analysis == nil)
        #expect(store.snapshot.provenances == [vad, word])

        let unchangedGeneration = store.snapshot.generation
        store.registerProvenances([vad])
        #expect(store.snapshot.generation == unchangedGeneration)
    }

    @Test func staleConditionalReplacementIsRejected() throws {
        let word = provenance(purpose: "word_boundary", strategyID: "word-v1")
        let vad = provenance(purpose: "vad_silence_boundaries", strategyID: "vad-v1")
        let analysis = try #require(makeAnalysis(provenances: [word]))
        let store = TranscriptSnapshotStore()
        let preparedFromGeneration = store.snapshot.generation
        store.replace(analysis: analysis, provenances: [word])
        let current = store.snapshot

        let accepted = store.replaceIfCurrent(
            generation: preparedFromGeneration,
            analysis: nil,
            provenances: [vad]
        )

        #expect(accepted == false)
        #expect(store.snapshot == current)
    }

    @Test func projectGenerationAdvancesAndRejectsAnEmptyPriorGeneration() {
        let store = TranscriptSnapshotStore()
        let priorGeneration = store.snapshot.generation

        store.beginProjectGeneration()

        #expect(store.snapshot.generation == priorGeneration + 1)
        #expect(store.snapshot.analysis == nil)
        #expect(store.snapshot.provenances.isEmpty)
        #expect(!store.replaceIfCurrent(
            generation: priorGeneration,
            analysis: nil,
            provenances: [.legacyUnknown]
        ))
        #expect(store.snapshot.generation == priorGeneration + 1)
        #expect(store.snapshot.provenances.isEmpty)
    }

    @Test func restorePublishesSavedContentAsANewGeneration() throws {
        let word = provenance(purpose: "word_boundary", strategyID: "word-v1")
        let analysis = try #require(makeAnalysis(provenances: [word]))
        let store = TranscriptSnapshotStore()
        store.replace(analysis: analysis, provenances: [word])
        let saved = store.snapshot
        store.clear()
        let clearedGeneration = store.snapshot.generation

        store.restore(saved)

        #expect(store.snapshot.generation == clearedGeneration + 1)
        #expect(store.snapshot.generation != saved.generation)
        #expect(store.snapshot.analysis == saved.analysis)
        #expect(store.snapshot.provenances == saved.provenances)
    }

    @Test func restoreAdvancesGenerationWhenSavedContentMatchesCurrentContent() throws {
        let word = provenance(purpose: "word_boundary", strategyID: "word-v1")
        let analysis = try #require(makeAnalysis(provenances: [word]))
        let store = TranscriptSnapshotStore()
        store.replace(analysis: analysis, provenances: [word])
        let saved = store.snapshot

        store.restore(saved)

        #expect(store.snapshot.generation == saved.generation + 1)
        #expect(store.snapshot.analysis == saved.analysis)
        #expect(store.snapshot.provenances == saved.provenances)
    }

    private func provenance(
        purpose: String,
        strategyID: String
    ) -> SpeechAnalysisProvenance {
        SpeechAnalysisProvenance(
            purpose: purpose,
            strategyID: strategyID,
            strategyVersion: "1",
            generatedByCommitSHA: "test",
            components: [],
            parameters: []
        )
    }

    private func makeAnalysis(
        provenances: [SpeechAnalysisProvenance]
    ) -> SpeechTimelineAnalysis? {
        SpeechTimelineAnalysisBuilder.make(
            recognitionJobID: UUID(),
            wordTimings: [],
            vadSpeechRanges: [],
            vadStatus: "unavailable",
            subtitleCues: [],
            canonicalFPS: 30,
            totalCanonicalFrames: 90,
            sourceFrameMaps: [],
            provenances: provenances
        )
    }
}
