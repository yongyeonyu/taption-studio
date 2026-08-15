import Foundation

struct SubtitleOverwriteSweepResolution: Equatable, Sendable {
    let proposal: SubtitleSegmentMergeProposal?
    let crossedSegmentIDs: [UUID]
    let crossedBoundaryFrames: [Int]

    static let empty = SubtitleOverwriteSweepResolution(
        proposal: nil,
        crossedSegmentIDs: [],
        crossedBoundaryFrames: []
    )
}

typealias SubtitleOverwriteSweepIndex = SubtitleOverwriteSweepEngineIndex
typealias SubtitleOverwriteSweepState = SubtitleOverwriteSweepEngineState

/// App proposal adapter for the package-owned overwrite-sweep index and state
/// machine. Document mutation and confirmation remain with the app.
enum SubtitleOverwriteSweepResolver {
    static func update(
        index: SubtitleOverwriteSweepIndex,
        state: inout SubtitleOverwriteSweepState,
        targetRange: SubtitleBoundaryFrameRange
    ) -> SubtitleOverwriteSweepResolution {
        map(
            SubtitleOverwriteSweepEngineAdapter.update(
                index: index,
                state: &state,
                targetRange: targetRange
            )
        )
    }

    static func finish(
        index: SubtitleOverwriteSweepIndex,
        state: inout SubtitleOverwriteSweepState,
        targetRange: SubtitleBoundaryFrameRange
    ) -> SubtitleOverwriteSweepResolution {
        map(
            SubtitleOverwriteSweepEngineAdapter.finish(
                index: index,
                state: &state,
                targetRange: targetRange
            )
        )
    }

    private static func map(
        _ resolution: SubtitleOverwriteSweepEngineResolution
    ) -> SubtitleOverwriteSweepResolution {
        SubtitleOverwriteSweepResolution(
            proposal: resolution.proposal.flatMap { proposal in
                let target: SubtitleSegmentMergeProposal.Target
                switch proposal.direction {
                case .previous:
                    target = .previous
                case .next:
                    target = .next
                case .none:
                    return nil
                }
                return SubtitleSegmentMergeProposal(
                    leftSegmentID:
                        proposal.selectedSegmentIDs.first
                            ?? proposal.anchorID,
                    rightSegmentID:
                        proposal.selectedSegmentIDs.last
                            ?? proposal.anchorID,
                    keepSegmentID: proposal.anchorID,
                    coveredSegmentIDs: proposal.coveredSegmentIDs,
                    selectedSegmentIDs: proposal.selectedSegmentIDs,
                    draggedSegmentID: proposal.anchorID,
                    target: target,
                    proposedStartFrame: proposal.proposedRange.startFrame,
                    proposedEndFrame: proposal.proposedRange.endFrame,
                    presentation: .overwriteSweep,
                    sourceRevision: proposal.sourceRevision
                )
            },
            crossedSegmentIDs: resolution.crossedSegmentIDs,
            crossedBoundaryFrames: resolution.crossedBoundaryFrames
        )
    }
}

nonisolated enum SubtitleSegmentUXSourceRevision {
    static func resolve(
        source: [SubtitleSegment],
        sourceFrameRanges: [UUID: SubtitleBoundaryFrameRange]
    ) -> UInt64 {
        SubtitleOverwriteSweepEngineAdapter.sourceRevision(
            source: source,
            sourceFrameRanges: sourceFrameRanges
        )
    }
}
