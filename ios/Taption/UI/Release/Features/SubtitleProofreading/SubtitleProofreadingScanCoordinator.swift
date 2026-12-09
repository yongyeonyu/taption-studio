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
    var sourceRevision: Int
    let language: String?
    let wordRange: NSRange
    let originalWord: String
    let suggestions: [String]
    let sources: [SubtitleProofreadingFindingSource]
    /// Set on a whole-line proposal: the full replacement text. Such a
    /// finding marks one word of the line and carries no word suggestions.
    var lineProposal: String? = nil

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
    private let rescanDelayNanoseconds: UInt64
    private var scanTask: Task<Void, Never>?
    private var generation: UUID?
    /// Cues the running task is checking; empty when no task runs.
    private var pendingCues: [SubtitleProofreadingScanCue] = []

    /// Edited cues are checked again one by one. A change that rewrites more
    /// cues than this (a translation, a restored project) drops their marks
    /// without starting a new model run.
    nonisolated static let maximumRescanCues = 12

    init(
        automaticProvider: @escaping Provider = { cues in
            await SubtitleProofreadingRuntime.scanWordCandidates(in: cues)
        },
        localLLMProvider: Provider? = nil,
        rescanDelayNanoseconds: UInt64 = 3_000_000_000
    ) {
        self.automaticProvider = automaticProvider
        self.localLLMProvider = localLLMProvider
        self.rescanDelayNanoseconds = rescanDelayNanoseconds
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
        guard providers(for: providerSelection) != nil else {
            status = .providerUnavailable
            return
        }
        start(scanning: snapshot.cues, secondPassDelay: 0)
    }

    /// The automatic scan shows the deterministic findings first, then merges
    /// what the local model adds. The second pass never removes one.
    private func providers(
        for selection: SubtitleProofreadingScanProviderSelection
    ) -> (first: Provider, second: Provider?)? {
        switch selection {
        case .automatic:
            return (automaticProvider, localLLMProvider)
        case .localLLM:
            guard let localLLMProvider else { return nil }
            return (localLLMProvider, nil)
        }
    }

    /// Checks `cues` and installs the result for those cues only; findings of
    /// every other cue stay as they are.
    private func start(
        scanning cues: [SubtitleProofreadingScanCue],
        secondPassDelay: UInt64
    ) {
        guard let providers = providers(for: providerSelection) else { return }
        let generation = UUID()
        self.generation = generation
        pendingCues = cues
        status = .scanning
        let scanned = Set(cues.map(\.segmentID))
        scanTask = Task { [weak self] in
            let candidates = await providers.first(cues)
            guard !Task.isCancelled, let self, self.generation == generation else { return }
            self.install(candidates, scanned: scanned)
            guard let secondPass = providers.second else {
                self.finishTask()
                return
            }
            if secondPassDelay > 0 {
                // Edits arrive in bursts: wait for a quiet moment so one model
                // run covers them. A newer edit cancels this task and takes
                // these cues along.
                try? await Task.sleep(nanoseconds: secondPassDelay)
                guard !Task.isCancelled, self.generation == generation else { return }
            }
            let added = await secondPass(cues)
            guard !Task.isCancelled, self.generation == generation else { return }
            if !added.isEmpty {
                self.install(candidates + added, scanned: scanned)
            }
            self.finishTask()
        }
    }

    private func finishTask() {
        scanTask = nil
        generation = nil
        pendingCues = []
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

    /// The text of one cue changed: only that cue loses its marks. It leaves
    /// the snapshot, so the next `rebase` sees it as edited and checks it
    /// again, also when the text was typed back to what it was.
    func invalidate(segmentID: UUID, sourceText: String) {
        guard let snapshot,
              let cue = snapshot.cues.first(where: { $0.segmentID == segmentID }),
              cue.text != sourceText else {
            return
        }
        self.snapshot = SubtitleProofreadingScanSnapshot(
            sourceName: snapshot.sourceName,
            sourceRevision: snapshot.sourceRevision,
            cues: snapshot.cues.filter { $0.segmentID != segmentID }
        )
        findingsBySegmentID[segmentID] = nil
    }

    /// The subtitles changed. Cues whose text is the same keep their marks;
    /// an edited or new cue loses its own and is checked again alone.
    func rebase(sourceRevision: Int, cues current: [SubtitleProofreadingScanCue]) {
        guard let snapshot, snapshot.sourceRevision != sourceRevision else { return }
        let knownText = Dictionary(
            snapshot.cues.map { ($0.segmentID, $0.text) },
            uniquingKeysWith: { first, _ in first }
        )
        var seen: Set<UUID> = []
        var kept: [SubtitleProofreadingScanCue] = []
        var changed: [SubtitleProofreadingScanCue] = []
        for cue in current where seen.insert(cue.segmentID).inserted {
            if knownText[cue.segmentID] == cue.text {
                kept.append(cue)
            } else if !cue.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                changed.append(cue)
            }
        }
        if changed.count > Self.maximumRescanCues {
            changed = []
        }
        // Cues an interrupted run had not finished are checked again too.
        let keptIDs = Set(kept.map(\.segmentID))
        let changedIDs = Set(changed.map(\.segmentID))
        let unfinished = pendingCues.filter {
            keptIDs.contains($0.segmentID) && !changedIDs.contains($0.segmentID)
        }
        let rescan = unfinished + changed
        guard !kept.isEmpty || !rescan.isEmpty else {
            cancelAndClear()
            return
        }

        cancelTask()
        self.snapshot = SubtitleProofreadingScanSnapshot(
            sourceName: snapshot.sourceName,
            sourceRevision: sourceRevision,
            cues: kept + changed
        )
        var findings: [UUID: [SubtitleProofreadingFinding]] = [:]
        for id in keptIDs {
            guard let old = findingsBySegmentID[id], !old.isEmpty else { continue }
            findings[id] = old.map {
                var finding = $0
                finding.sourceRevision = sourceRevision
                return finding
            }
        }
        findingsBySegmentID = findings
        if rescan.isEmpty {
            status = .available
        } else {
            start(scanning: rescan, secondPassDelay: rescanDelayNanoseconds)
        }
    }

    /// "Ignore" on a whole-line proposal: only that proposal goes away.
    func ignoreLineProposal(segmentID: UUID) {
        guard let findings = findingsBySegmentID[segmentID] else { return }
        let kept = findings.filter { $0.lineProposal == nil }
        findingsBySegmentID[segmentID] = kept.isEmpty ? nil : kept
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
        scanned: Set<UUID>
    ) {
        guard let snapshot else { return }
        let cuesByID = Dictionary(
            snapshot.cues.filter { scanned.contains($0.segmentID) }.map { ($0.segmentID, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        var findingsByID: [SubtitleProofreadingFinding.ID: SubtitleProofreadingFinding] = [:]
        var order: [SubtitleProofreadingFinding.ID] = []

        for candidate in candidates where candidate.lineProposal == nil {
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

        // Whole-line proposals come after every word finding is placed: a
        // spelling finding keeps its word, and the line proposal marks the
        // nearest word no spelling finding uses. One per cue; with no free
        // word the proposal is dropped.
        var lineSegments: Set<UUID> = []
        for candidate in candidates {
            guard let proposed = candidate.lineProposal,
                  let cue = cuesByID[candidate.segmentID],
                  candidate.sourceText == cue.text,
                  !lineSegments.contains(cue.segmentID),
                  LocalLLMLineProposalPolicy.accepts(original: cue.text, proposed: proposed) else {
                continue
            }
            let source = cue.text as NSString
            let anchor = LocalLLMLineProposalPolicy
                .anchorWordRanges(original: cue.text, proposed: proposed)
                .first { range in
                    !findingsByID.values.contains {
                        $0.segmentID == cue.segmentID
                            && NSIntersectionRange($0.wordRange, range).length > 0
                    }
                }
            guard let anchor,
                  let wordRange = SubtitleProofreadingPolicy.wordRange(validating: anchor, in: cue.text) else {
                continue
            }
            let finding = SubtitleProofreadingFinding(
                segmentID: cue.segmentID,
                sourceText: cue.text,
                sourceRevision: snapshot.sourceRevision,
                language: candidate.language,
                wordRange: wordRange,
                originalWord: source.substring(with: wordRange),
                suggestions: [],
                sources: [.localLLM],
                lineProposal: proposed
            )
            lineSegments.insert(cue.segmentID)
            findingsByID[finding.id] = finding
            order.append(finding.id)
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
        var merged = findingsBySegmentID
        for segmentID in scanned {
            merged[segmentID] = grouped[segmentID]
        }
        findingsBySegmentID = merged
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
        pendingCues = []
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
