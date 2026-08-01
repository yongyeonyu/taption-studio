import Foundation

enum SubtitleSegmentUXCommitPlan: Equatable, Sendable {
    case unchanged(segmentID: UUID, sourceRevision: UInt64)
    case applyMove(
        segmentID: UUID,
        targetRange: SubtitleBoundaryFrameRange,
        sourceRevision: UInt64
    )
    case requestOverwriteConfirmation(
        proposal: SubtitleSegmentMergeProposal,
        dashedBoundaryFrames: [Int],
        sourceRevision: UInt64
    )
}
