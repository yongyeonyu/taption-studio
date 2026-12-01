import Combine
import Foundation
import TaptionSpeechPolicy

/// Filler/silence cleanup (`AIASST1128` Part B, `FEAT-031` on-device tier).
///
/// Owns the popup state machine: detection off the main actor, selection
/// (row toggle, select-all, a scrub across the candidate strip selects every
/// candidate it covers by at least 30%), stale-snapshot rejection, and the one
/// apply that hands a cut plan to the timeline owner. It never edits the
/// document itself; `ContentViewModel+SpeechCleanup.swift` applies the plan as
/// one undo step.
@MainActor
final class SpeechCleanupCoordinator: ObservableObject {
    struct Dependencies {
        var snapshot: @MainActor () -> SpeechCleanupSnapshotResult
        var currentRevision: @MainActor () -> SpeechCleanupRevision?
        var applyCutPlan: @MainActor ([SpeechCleanupFrameRange]) async -> SpeechCleanupApplyResult
        var undo: @MainActor () -> Bool
        var log: @MainActor (String, [String: Int]) -> Void = { _, _ in }
    }

    @Published private(set) var state: SpeechCleanupState?
    /// Selected cut ranges kept as timeline stripes after the popup closes
    /// without applying (owner choice 2026-12-01). Cleared when the popup
    /// opens again or a closed list has nothing selected.
    @Published private(set) var timelineMarks: SpeechCleanupTimelineMarks?
    var dependencies: Dependencies?
    private var detectionTask: Task<Void, Never>?
    private var generation = 0

    /// Minimum share of a candidate a scrub must cover to select it (PENCIL1128 3.3).
    static let scrubMinimumOverlap = 0.3

    func present() {
        detectionTask?.cancel()
        generation &+= 1
        timelineMarks = nil
        guard let dependencies else { return }
        switch dependencies.snapshot() {
        case .unavailable(let reason):
            state = SpeechCleanupState(unavailable: reason)
        case .ready(let input):
            state = SpeechCleanupState(input: input, phase: .analyzing)
            let expected = generation
            detectionTask = Task { [weak self] in
                let candidates = await Self.detect(input)
                guard !Task.isCancelled else { return }
                self?.finishDetection(candidates, generation: expected)
            }
        }
    }

    /// Awaits the running detection; tests use it instead of sleeping.
    func waitForDetection() async {
        await detectionTask?.value
    }

    func dismiss() {
        detectionTask?.cancel()
        detectionTask = nil
        generation &+= 1
        timelineMarks = Self.retainedMarks(from: state, currentRevision: dependencies?.currentRevision())
        state = nil
    }

    /// Stripes survive a close only for a fresh, unapplied list with a
    /// selection, found on the document as it is now.
    static func retainedMarks(
        from state: SpeechCleanupState?,
        currentRevision: SpeechCleanupRevision?
    ) -> SpeechCleanupTimelineMarks? {
        guard let state, state.isSelectable, let revision = state.revision,
              revision == currentRevision else { return nil }
        let plan = state.selectedCutPlan
        guard !plan.isEmpty else { return nil }
        return SpeechCleanupTimelineMarks(
            ranges: plan,
            timelineRevision: revision.timeline,
            totalFrames: state.totalFrames
        )
    }

    func toggle(_ candidateID: String) {
        guard var current = state, current.isSelectable,
              current.candidates.contains(where: { $0.id == candidateID }) else { return }
        if current.selectedIDs.contains(candidateID) {
            current.selectedIDs.remove(candidateID)
        } else {
            current.selectedIDs.insert(candidateID)
        }
        state = current
    }

    func selectAllCuttable() {
        guard var current = state, current.isSelectable else { return }
        current.selectedIDs = Set(current.candidates.filter { $0.kind.isCutSuggested }.map(\.id))
        state = current
    }

    func clearSelection() {
        guard var current = state, current.isSelectable else { return }
        current.selectedIDs = []
        state = current
    }

    /// A scrub (finger or Pencil) across the candidate strip. Adds every
    /// candidate the scrubbed frames cover by at least 30%; review-only
    /// (sparse) marks are never added, so they cannot slip into the cut.
    func scrub(_ range: SpeechCleanupFrameRange) {
        guard var current = state, current.isSelectable, !range.isEmpty else { return }
        let covered = SpeechCleanupCandidateDetector.candidates(
            current.candidates.filter { $0.kind.isCutSuggested },
            coveredBy: range,
            minimumOverlap: Self.scrubMinimumOverlap
        )
        current.selectedIDs.formUnion(covered.map(\.id))
        state = current
    }

    /// Cuts the selected ranges. Refuses when the document changed since the
    /// candidates were found, so a plan is never applied to other frames.
    func applySelected() async {
        guard var current = state, current.isSelectable, let dependencies else { return }
        let plan = current.selectedCutPlan
        guard !plan.isEmpty else { return }
        guard dependencies.currentRevision() == current.revision else {
            current.phase = .stale
            state = current
            dependencies.log("speech_cleanup_apply_stale", ["range_count": plan.count])
            return
        }
        current.phase = .applying
        state = current
        let expected = generation
        let result = await dependencies.applyCutPlan(plan)
        guard expected == generation, var after = state else { return }
        switch result {
        case .applied(let removedFrames):
            after.phase = .applied(rangeCount: plan.count, removedFrames: removedFrames)
        case .refused:
            after.phase = .failed
        }
        state = after
        dependencies.log("speech_cleanup_apply_finished", [
            "range_count": plan.count,
            "applied": result == .refused ? 0 : 1
        ])
    }

    /// Undo of the cut just applied (one step), then a fresh search.
    func undoLastApply() {
        guard case .applied = state?.phase, let dependencies, dependencies.undo() else { return }
        present()
    }

    private func finishDetection(_ candidates: [SpeechCleanupCandidate], generation expected: Int) {
        guard expected == generation, var current = state, current.phase == .analyzing else { return }
        current.candidates = candidates
        current.selectedIDs = Set(candidates.filter { $0.kind.isCutSuggested }.map(\.id))
        current.phase = .ready
        state = current
        dependencies?.log("speech_cleanup_detected", [
            "candidate_count": candidates.count,
            "cut_candidate_count": current.selectedIDs.count
        ])
    }

    nonisolated private static func detect(_ input: SpeechCleanupInput) async -> [SpeechCleanupCandidate] {
        await Task.detached(priority: .userInitiated) {
            SpeechCleanupCandidateDetector.detect(
                cues: input.cues,
                speechRegions: input.speechRegions,
                totalFrames: input.totalFrames,
                configuration: SpeechCleanupConfiguration(framesPerSecond: input.fps)
            )
        }.value
    }
}
