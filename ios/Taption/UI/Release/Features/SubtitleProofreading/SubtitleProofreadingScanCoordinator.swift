import Combine
import Foundation
import TaptionSubtitlePolicy

nonisolated enum SubtitleProofreadingScanProviderSelection: String, Equatable, Sendable {
    case automatic
    case localLLM
}

nonisolated enum SubtitleProofreadingScanStatus: Equatable, Sendable {
    case idle
    case scanning
    case available
    case providerUnavailable
}

nonisolated struct SubtitleProofreadingScanSnapshot: Equatable, Sendable {
    let sourceName: String
    let sourceRevision: Int
    let cues: [SubtitleProofreadingScanCue]
}

nonisolated struct SubtitleProofreadingFinding: Equatable, Identifiable, Sendable {
    nonisolated struct ID: Equatable, Hashable, Sendable {
        let segmentID: UUID
        let sourceRevision: Int
        let location: Int
        let length: Int
        let originalWord: String
    }

    let segmentID: UUID
    let sourceText: String
    let sourceRevision: Int
    let language: String?
    let wordRange: NSRange
    let originalWord: String
    let suggestions: [String]
    let sources: [SubtitleProofreadingFindingSource]

    var id: ID {
        ID(
            segmentID: segmentID,
            sourceRevision: sourceRevision,
            location: wordRange.location,
            length: wordRange.length,
            originalWord: originalWord
        )
    }
}

@MainActor
final class SubtitleProofreadingScanCoordinator: ObservableObject {
    typealias Provider = @Sendable (
        _ cues: [SubtitleProofreadingScanCue]
    ) async -> [SubtitleProofreadingWordCandidate]

    /// QWNOPN1208: the shared scan adds the local model's word proposals to
    /// the deterministic ones. With no model installed it adds nothing.
    static let shared = SubtitleProofreadingScanCoordinator(
        localLLMProvider: { await LocalLLMProofreadingProvider.candidates(in: $0) }
    )

    @Published private(set) var snapshot: SubtitleProofreadingScanSnapshot?
    @Published private(set) var findingsBySegmentID: [UUID: [SubtitleProofreadingFinding]] = [:]
    @Published private(set) var status: SubtitleProofreadingScanStatus = .idle
    @Published private(set) var providerSelection: SubtitleProofreadingScanProviderSelection = .automatic

    private let automaticProvider: Provider
    private let localLLMProvider: Provider?
    private var scanTask: Task<Void, Never>?
    private var generation: UUID?

    init(
        automaticProvider: @escaping Provider = { cues in
            await SubtitleProofreadingRuntime.scanWordCandidates(in: cues)
        },
        localLLMProvider: Provider? = nil
    ) {
        self.automaticProvider = automaticProvider
        self.localLLMProvider = localLLMProvider
    }

    func scan(
        _ snapshot: SubtitleProofreadingScanSnapshot,
        providerSelection: SubtitleProofreadingScanProviderSelection = .automatic
    ) {
        cancelTask()
        self.snapshot = snapshot
        self.providerSelection = providerSelection
        findingsBySegmentID = [:]

        guard !snapshot.cues.isEmpty else {
            status = .available
            return
        }
        var cueIDs: Set<UUID> = []
        guard snapshot.cues.allSatisfy({ cue in
            !cue.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && cueIDs.insert(cue.segmentID).inserted
        }) else {
            status = .providerUnavailable
            return
        }
        let provider: Provider
        // The automatic scan shows the deterministic findings first, then
        // merges what the local model adds. The second pass never removes one.
        let secondPass: Provider?
        switch providerSelection {
        case .automatic:
            provider = automaticProvider
            secondPass = localLLMProvider
        case .localLLM:
            guard let localLLMProvider else {
                status = .providerUnavailable
                return
            }
            provider = localLLMProvider
            secondPass = nil
        }

        let generation = UUID()
        self.generation = generation
        status = .scanning
        scanTask = Task { [weak self] in
            let candidates = await provider(snapshot.cues)
            guard !Task.isCancelled,
                  let self,
                  self.generation == generation,
                  self.snapshot == snapshot else {
                return
            }
            self.install(candidates, for: snapshot)
            guard let secondPass else {
                self.scanTask = nil
                return
            }
            let added = await secondPass(snapshot.cues)
            guard !Task.isCancelled,
                  self.generation == generation,
                  self.snapshot == snapshot else {
                return
            }
            if !added.isEmpty {
                self.install(candidates + added, for: snapshot)
            }
            self.scanTask = nil
        }
    }

    func findings(
        for segmentID: UUID,
        sourceRevision: Int,
        sourceText: String
    ) -> [SubtitleProofreadingFinding] {
        guard snapshot?.sourceRevision == sourceRevision else { return [] }
        return (findingsBySegmentID[segmentID] ?? []).filter {
            $0.sourceRevision == sourceRevision && $0.sourceText == sourceText
        }
    }

    func invalidate(sourceRevision: Int) {
        guard let snapshot, snapshot.sourceRevision != sourceRevision else { return }
        cancelAndClear()
    }

    func invalidate(sourceName: String) {
        guard let snapshot, snapshot.sourceName != sourceName else { return }
        cancelAndClear()
    }

    func invalidate(segmentID: UUID, sourceText: String) {
        guard let cue = snapshot?.cues.first(where: { $0.segmentID == segmentID }),
              cue.text != sourceText else {
            return
        }
        cancelAndClear()
    }

    func cancelAndClear() {
        cancelTask()
        guard snapshot != nil || !findingsBySegmentID.isEmpty || status != .idle else {
            return
        }
        snapshot = nil
        findingsBySegmentID = [:]
        status = .idle
        providerSelection = .automatic
    }

    private func install(
        _ candidates: [SubtitleProofreadingWordCandidate],
        for snapshot: SubtitleProofreadingScanSnapshot
    ) {
        let cuesByID = Dictionary(
            uniqueKeysWithValues: snapshot.cues.map { ($0.segmentID, $0) }
        )
        var findingsByID: [SubtitleProofreadingFinding.ID: SubtitleProofreadingFinding] = [:]
        var order: [SubtitleProofreadingFinding.ID] = []

        for candidate in candidates {
            guard let cue = cuesByID[candidate.segmentID],
                  candidate.sourceText == cue.text,
                  let wordRange = SubtitleProofreadingPolicy.wordRange(
                    validating: candidate.wordRange,
                    in: cue.text
                  ) else {
                continue
            }
            let originalWord = (cue.text as NSString).substring(with: wordRange)
            guard originalWord == candidate.originalWord else { continue }
            var seenSuggestions: Set<String> = []
            let suggestions = candidate.suggestions.filter {
                !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    && $0 != originalWord
                    && seenSuggestions.insert($0).inserted
            }
            var seenSources: Set<SubtitleProofreadingFindingSource> = []
            let sources = candidate.sources.filter { seenSources.insert($0).inserted }
            guard !suggestions.isEmpty, !sources.isEmpty else { continue }

            let finding = SubtitleProofreadingFinding(
                segmentID: candidate.segmentID,
                sourceText: cue.text,
                sourceRevision: snapshot.sourceRevision,
                language: candidate.language,
                wordRange: wordRange,
                originalWord: originalWord,
                suggestions: suggestions,
                sources: sources
            )
            if let existing = findingsByID[finding.id] {
                findingsByID[finding.id] = Self.merging(existing, finding)
            } else {
                findingsByID[finding.id] = finding
                order.append(finding.id)
            }
        }

        var grouped: [UUID: [SubtitleProofreadingFinding]] = [:]
        for id in order {
            guard let finding = findingsByID[id] else { continue }
            grouped[finding.segmentID, default: []].append(finding)
        }
        for segmentID in grouped.keys {
            grouped[segmentID]?.sort {
                if $0.wordRange.location != $1.wordRange.location {
                    return $0.wordRange.location < $1.wordRange.location
                }
                return $0.wordRange.length < $1.wordRange.length
            }
        }
        findingsBySegmentID = grouped
        status = .available
    }

    private static func merging(
        _ lhs: SubtitleProofreadingFinding,
        _ rhs: SubtitleProofreadingFinding
    ) -> SubtitleProofreadingFinding {
        var seenSuggestions = Set(lhs.suggestions)
        let suggestions = lhs.suggestions + rhs.suggestions.filter {
            seenSuggestions.insert($0).inserted
        }
        var seenSources = Set(lhs.sources)
        let sources = lhs.sources + rhs.sources.filter {
            seenSources.insert($0).inserted
        }
        return SubtitleProofreadingFinding(
            segmentID: lhs.segmentID,
            sourceText: lhs.sourceText,
            sourceRevision: lhs.sourceRevision,
            language: lhs.language ?? rhs.language,
            wordRange: lhs.wordRange,
            originalWord: lhs.originalWord,
            suggestions: suggestions,
            sources: sources
        )
    }

    private func cancelTask() {
        scanTask?.cancel()
        scanTask = nil
        generation = nil
    }

    deinit {
        scanTask?.cancel()
    }
}

extension SubtitleProofreadingScanCoordinator {
    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm` (generated, REL1116ALL).
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \SubtitleProofreadingScanCoordinator.snapshot,
            \SubtitleProofreadingScanCoordinator._snapshot,
            \SubtitleProofreadingScanCoordinator.findingsBySegmentID,
            \SubtitleProofreadingScanCoordinator._findingsBySegmentID,
            \SubtitleProofreadingScanCoordinator.status,
            \SubtitleProofreadingScanCoordinator._status,
            \SubtitleProofreadingScanCoordinator.providerSelection,
            \SubtitleProofreadingScanCoordinator._providerSelection
        ]
    }
}
