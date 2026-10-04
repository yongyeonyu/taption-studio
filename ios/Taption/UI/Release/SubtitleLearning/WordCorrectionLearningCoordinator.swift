import Combine
import Foundation

extension Notification.Name {
    static let taptionWordCorrectionEditCommitted = Notification.Name("TaptionWordCorrectionEditCommitted")
}

/// Owns recognition originals, human edit drafts and the cancellable AI review.
/// The document owner only stages text and installs one revision-gated result.
@MainActor
final class WordCorrectionLearningCoordinator {
    private(set) var baseline: WordCorrectionRecognitionBaseline?
    var frozenNote: WordCorrectionNote?
    var frozenAutoApply: Bool?
    private weak var model: ContentViewModel?
    private let directory: URL
    private let reviewer: @Sendable (String, String, String, String?) async -> Bool
    private var cuesByID: [UUID: WordCorrectionRecognitionBaseline.Cue] = [:]
    private var pending: [UUID: String] = [:]
    private var generation = UUID()
    private var reviewTask: Task<Void, Never>?
    private var commitObserver: AnyCancellable?

    init(model: ContentViewModel, directory: URL = ContentViewModel.wordCorrectionNoteDirectory(),
         reviewer: @escaping @Sendable (String, String, String, String?) async -> Bool = {
             await WordCorrectionAppleReviewRuntime.approve(from: $0, to: $1, context: $2, language: $3)
         }) {
        self.model = model
        self.directory = directory
        self.reviewer = reviewer
        commitObserver = NotificationCenter.default.publisher(for: .taptionWordCorrectionEditCommitted)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] notification in
                let id = notification.object as? UUID
                Task { @MainActor [weak self] in self?.commit(segmentID: id) }
            }
    }

    func restore(_ baseline: WordCorrectionRecognitionBaseline?) {
        cancelPending()
        self.baseline = baseline?.isValid == true ? baseline : nil
        cuesByID = Dictionary((self.baseline?.cues ?? []).map { ($0.id, $0) },
                              uniquingKeysWith: { first, _ in first })
    }

    func stage(_ segment: SubtitleSegment) {
        guard let cue = cuesByID[segment.id], !segment.isGap, timingMatches(segment, cue: cue) else { return }
        // Staging is O(1); neither a diff nor AI runs in the input callback.
        reviewTask?.cancel()
        generation = UUID()
        pending[segment.id] = segment.text
    }

    func cancelPending() {
        reviewTask?.cancel()
        reviewTask = nil
        generation = UUID()
        pending.removeAll()
    }

    func awaitPendingReview() async { await reviewTask?.value }

    private func timingMatches(_ segment: SubtitleSegment, cue: WordCorrectionRecognitionBaseline.Cue) -> Bool {
        guard let baseline else { return false }
        return cue.startFrame == FrameClockSync.frame(for: segment.start, fps: baseline.fps, mode: .nearest)
            && cue.endFrame == FrameClockSync.frame(for: segment.end, fps: baseline.fps, mode: .nearest)
    }

    func commit(segmentID: UUID? = nil) {
        guard let model, !model.isBatchCaptionQueueWorker, let baseline else { return }
        let ids = segmentID.map { [$0] } ?? Array(pending.keys)
        var observations: [WordCorrectionLearningObservation] = []
        for id in ids {
            guard !SubtitleTextCompositionState.isComposing(id),
                  let text = pending.removeValue(forKey: id),
                  let cue = cuesByID[id], let current = model.subtitle(for: id),
                  current.text == text, timingMatches(current, cue: cue) else { continue }
            observations.append(WordCorrectionLearningObservation(before: cue.text, after: text,
                cueIdentity: cue.observationID, language: baseline.language))
        }
        guard !observations.isEmpty else { return }
        reviewTask?.cancel()
        let generation = UUID()
        self.generation = generation
        let revision = model.subtitleSourceRevision
        let directory = directory
        let reviewer = reviewer
        reviewTask = Task { [weak self, weak model] in
            let candidates = await CorrectionSuggestionPersistence.shared.record(observations, directory: directory)
            for candidate in candidates {
                guard !Task.isCancelled, let self, let model, self.generation == generation,
                      model.subtitleSourceRevision == revision else { return }
                // Recognition, export and live gestures have priority. A review
                // is advisory and can wait; stale input never gets applied.
                while model.whisperUserRecognitionTask != nil || model.isSubtitleVideoExportInProgress
                    || WordCorrectionAppleReviewRuntime.hasPriorityWork
                    || BackgroundAnalysisInteractionGate.shared.isInteractionActive {
                    guard !Task.isCancelled, self.generation == generation,
                          model.subtitleSourceRevision == revision else { return }
                    try? await Task.sleep(nanoseconds: 200_000_000)
                }
                let approved = await reviewer(candidate.rule.from, candidate.rule.to,
                    candidate.context, candidate.rule.scopeLanguage)
                guard approved, !Task.isCancelled, self.generation == generation,
                      model.subtitleSourceRevision == revision,
                      model.whisperUserRecognitionTask == nil, !model.isSubtitleVideoExportInProgress,
                      !WordCorrectionAppleReviewRuntime.hasPriorityWork,
                      !BackgroundAnalysisInteractionGate.shared.isInteractionActive else { continue }
                guard await CorrectionSuggestionPersistence.shared.register(candidate, directory: directory) else { continue }
                // Registration survives, but a new project/revision is never
                // mutated by the old review. The next explicit run uses it.
                guard !Task.isCancelled, self.generation == generation,
                      model.subtitleSourceRevision == revision else { return }
                _ = await model.applyWordCorrectionsAsync(language: baseline.language,
                    note: WordCorrectionNote(rules: [candidate.rule]))
                // Applying one new rule changed the revision. Other candidates
                // are deliberately re-evaluated after the next human commit.
                return
            }
        }
    }
}
