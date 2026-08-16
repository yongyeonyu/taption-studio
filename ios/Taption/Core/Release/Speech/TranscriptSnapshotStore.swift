import Foundation

/// Canonical recognition evidence for one project generation. Editable
/// subtitles and source-caption overlays deliberately live in separate owners.
nonisolated struct TranscriptSnapshot: Equatable, Sendable {
    static let empty = TranscriptSnapshot()

    let generation: UInt64
    let analysis: SpeechTimelineAnalysis?
    let provenances: [SpeechAnalysisProvenance]

    init(
        generation: UInt64 = 0,
        analysis: SpeechTimelineAnalysis? = nil,
        provenances: [SpeechAnalysisProvenance] = []
    ) {
        self.generation = generation
        self.analysis = analysis
        self.provenances = SpeechAnalysisProvenance.normalized(provenances)
    }
}

/// Main-actor owner of canonical Transcript evidence. Every accepted command
/// publishes one immutable snapshot so analysis and provenance can never be
/// observed from different project generations.
@MainActor
final class TranscriptSnapshotStore {
    private(set) var snapshot: TranscriptSnapshot

    init(snapshot: TranscriptSnapshot = .empty) {
        self.snapshot = snapshot
    }

    /// Starts a new project-owned generation even when the store is already
    /// empty. Project transitions use this command so an asynchronous result
    /// prepared from an empty prior project still fails its generation check.
    func beginProjectGeneration() {
        snapshot = TranscriptSnapshot(
            generation: snapshot.generation &+ 1,
            analysis: nil,
            provenances: []
        )
    }

    func replace(
        analysis: SpeechTimelineAnalysis?,
        provenances: [SpeechAnalysisProvenance]
    ) {
        publish(analysis: analysis, provenances: provenances)
    }

    /// Conditional command for asynchronous producers. A result prepared from
    /// an older Transcript generation is rejected instead of overwriting a
    /// newer project or recognition result.
    @discardableResult
    func replaceIfCurrent(
        generation: UInt64,
        analysis: SpeechTimelineAnalysis?,
        provenances: [SpeechAnalysisProvenance]
    ) -> Bool {
        guard snapshot.generation == generation else { return false }
        publish(analysis: analysis, provenances: provenances)
        return true
    }

    func restore(_ savedSnapshot: TranscriptSnapshot) {
        snapshot = TranscriptSnapshot(
            generation: snapshot.generation &+ 1,
            analysis: savedSnapshot.analysis,
            provenances: savedSnapshot.provenances
        )
    }

    /// Replaces only purposes represented by `values`. Empty input is a no-op.
    func registerProvenances(
        _ values: [SpeechAnalysisProvenance],
        clearingAnalysis: Bool = false
    ) {
        let normalized = SpeechAnalysisProvenance.normalized(values)
        guard !normalized.isEmpty else { return }
        let purposes = Set(normalized.map(\.purpose))
        let retained = snapshot.provenances.filter { !purposes.contains($0.purpose) }
        publish(
            analysis: clearingAnalysis ? nil : snapshot.analysis,
            provenances: retained + normalized
        )
    }

    func removeProvenances(
        forPurposes purposes: Set<String>,
        clearingAnalysis: Bool = false
    ) {
        publish(
            analysis: clearingAnalysis ? nil : snapshot.analysis,
            provenances: snapshot.provenances.filter { !purposes.contains($0.purpose) }
        )
    }

    func clear() {
        publish(analysis: nil, provenances: [])
    }

    private func publish(
        analysis: SpeechTimelineAnalysis?,
        provenances: [SpeechAnalysisProvenance]
    ) {
        let normalized = SpeechAnalysisProvenance.normalized(provenances)
        guard analysis != snapshot.analysis || normalized != snapshot.provenances else {
            return
        }
        snapshot = TranscriptSnapshot(
            generation: snapshot.generation &+ 1,
            analysis: analysis,
            provenances: normalized
        )
    }
}
