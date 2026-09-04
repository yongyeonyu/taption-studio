import Foundation
import TaptionSubtitleLearningKit

extension ContentViewModel {
    /// Installs a reviewed learning proposal as one canonical edit. Validation
    /// is repeated against the live document so a late result cannot mutate a
    /// newer subtitle revision.
    @discardableResult
    func applySubtitleLearningProposalBatch(
        _ batch: SubtitleLearningReviewedProposalBatch
    ) -> Bool {
        guard !batch.proposals.isEmpty,
              batch.generation > 0,
              batch.sourceRevision == subtitleSourceRevision else {
            return false
        }

        let fps = FrameClockSync.normalizeFPS(videoState.normalizedFPS)
        guard FrameClockSync.normalizeFPS(batch.sourceFPS) == fps else { return false }
        let snapshot = SubtitleLearningReviewedProposalBatch.snapshot(
            captions: subtitles,
            generation: batch.generation,
            sourceRevision: batch.sourceRevision,
            sourceFPS: fps
        )
        guard !snapshot.cues.isEmpty else { return false }

        var fieldsByCueID: [String: SubtitleLearningMergedCueChange] = [:]
        var kinds = Set<SubtitleLearningProposalKind>()
        for proposal in batch.proposals {
            guard kinds.insert(proposal.kind).inserted,
                  (try? SubtitleLearningProposalValidator.validate(
                    proposal: proposal,
                    against: snapshot
                  )) != nil else {
                return false
            }
            for change in proposal.cues {
                var merged = fieldsByCueID[change.cueID] ?? .init()
                guard merged.merge(change) else { return false }
                fieldsByCueID[change.cueID] = merged
            }
        }

        let before = subtitles
        var changedIDs = Set<UUID>()
        let updated = before.map { segment -> SubtitleSegment in
            guard !segment.isGap,
                  let change = fieldsByCueID[segment.id.uuidString] else {
                return segment
            }
            var result = segment
            if let text = change.text {
                result = result.updatingText(text)
            }
            if change.startFrame != nil || change.endFrame != nil {
                let currentStart = FrameClockSync.frame(
                    for: max(0, result.start),
                    fps: fps,
                    mode: .nearest
                )
                let currentEnd = max(
                    currentStart + 1,
                    FrameClockSync.frame(
                        for: max(result.start, result.end),
                        fps: fps,
                        mode: .nearest
                    )
                )
                result = result.updatingTiming(
                    startFrame: change.startFrame ?? currentStart,
                    endFrame: change.endFrame ?? currentEnd,
                    fps: fps
                )
            }
            if result != segment { changedIDs.insert(segment.id) }
            return result
        }
        guard !changedIDs.isEmpty else { return false }

        suppressCorrectionSuggestionRecording = true
        subtitles = updated
        registerSubtitleEdit(before: before, changedSegmentIDs: changedIDs)
        suppressCorrectionSuggestionRecording = false
        logAutomation(
            "subtitle_learning_proposal_applied",
            fields: [
                "artifact_count": .int(batch.proposals.compactMap(\.artifactID).count),
                "changed_segment_count": .int(changedIDs.count),
                "proposal_count": .int(batch.proposals.count),
                "source_revision": .int(batch.sourceRevision),
                "status": .string("ok")
            ]
        )
        return true
    }
}

private struct SubtitleLearningMergedCueChange {
    var text: String?
    var startFrame: Int?
    var endFrame: Int?

    mutating func merge(_ change: SubtitleLearningCueChange) -> Bool {
        guard Self.merge(change.text, into: &text),
              Self.merge(change.startFrame, into: &startFrame),
              Self.merge(change.endFrame, into: &endFrame) else {
            return false
        }
        return true
    }

    private static func merge<Value: Equatable>(
        _ proposed: Value?,
        into current: inout Value?
    ) -> Bool {
        guard let proposed else { return true }
        if let current { return current == proposed }
        current = proposed
        return true
    }
}
