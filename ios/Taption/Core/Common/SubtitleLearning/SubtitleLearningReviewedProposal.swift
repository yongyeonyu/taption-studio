import Foundation
import TaptionSubtitleLearningKit

/// A user-reviewed set of learning proposals that must be committed as one
/// document edit. Every proposal is bound to the same immutable frame snapshot.
nonisolated struct SubtitleLearningReviewedProposalBatch: Equatable, Sendable {
    let generation: UInt64
    let sourceRevision: Int
    let sourceFPS: Double
    let proposals: [SubtitleLearningProposal]

    var proposedChangeCount: Int {
        proposals.reduce(0) { $0 + $1.cues.count }
    }

    static func snapshot(
        captions: [SubtitleSegment],
        generation: UInt64,
        sourceRevision: Int,
        sourceFPS: Double
    ) -> SubtitleLearningCanonicalCueSnapshot {
        let fps = FrameClockSync.normalizeFPS(sourceFPS)
        return SubtitleLearningCanonicalCueSnapshot(
            generation: generation,
            sourceRevision: sourceRevision,
            cues: captions.compactMap { segment in
                guard !segment.isGap, !segment.isBlankSubtitle else { return nil }
                let startFrame = FrameClockSync.frame(
                    for: max(0, segment.start),
                    fps: fps,
                    mode: .nearest
                )
                let endFrame = max(
                    startFrame + 1,
                    FrameClockSync.frame(
                        for: max(segment.start, segment.end),
                        fps: fps,
                        mode: .nearest
                    )
                )
                return SubtitleLearningCueSnapshot(
                    cueID: segment.id,
                    text: segment.text,
                    startFrame: startFrame,
                    endFrame: endFrame
                )
            }
        )
    }
}
