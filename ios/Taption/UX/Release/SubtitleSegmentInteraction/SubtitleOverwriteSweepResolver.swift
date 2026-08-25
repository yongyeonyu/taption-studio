import Foundation
import TaptionCoreEngine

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
    static func map(
        _ resolution: PackagedSubtitleOverwriteSweepResolution
    ) -> SubtitleOverwriteSweepResolution {
        SubtitleOverwriteSweepResolution(
            proposal: resolution.proposal.flatMap { proposal(from: $0) },
            crossedSegmentIDs: resolution.crossedSegmentIDs,
            crossedBoundaryFrames: resolution.crossedBoundaryFrames
        )
    }

    static func proposal(
        from packagedProposal: PackagedSubtitleOverwriteSweepProposal
    ) -> SubtitleSegmentMergeProposal? {
        let target: SubtitleSegmentMergeProposal.Target
        switch packagedProposal.direction {
        case .previous:
            target = .previous
        case .next:
            target = .next
        case .none:
            return nil
        }
        return makeProposal(
            anchorID: packagedProposal.anchorID,
            coveredSegmentIDs: packagedProposal.coveredSegmentIDs,
            selectedSegmentIDs: packagedProposal.selectedSegmentIDs,
            target: target,
            proposedStartFrame: packagedProposal.proposedRange.startFrame,
            proposedEndFrame: packagedProposal.proposedRange.endFrame,
            sourceRevision: packagedProposal.sourceRevision
        )
    }

    private static func proposal(
        from engineProposal: SubtitleOverwriteSweepEngineProposal
    ) -> SubtitleSegmentMergeProposal? {
        let target: SubtitleSegmentMergeProposal.Target
        switch engineProposal.direction {
        case .previous:
            target = .previous
        case .next:
            target = .next
        case .none:
            return nil
        }
        return makeProposal(
            anchorID: engineProposal.anchorID,
            coveredSegmentIDs: engineProposal.coveredSegmentIDs,
            selectedSegmentIDs: engineProposal.selectedSegmentIDs,
            target: target,
            proposedStartFrame: engineProposal.proposedRange.startFrame,
            proposedEndFrame: engineProposal.proposedRange.endFrame,
            sourceRevision: engineProposal.sourceRevision
        )
    }

    private static func makeProposal(
        anchorID: UUID,
        coveredSegmentIDs: [UUID],
        selectedSegmentIDs: [UUID],
        target: SubtitleSegmentMergeProposal.Target,
        proposedStartFrame: Int,
        proposedEndFrame: Int,
        sourceRevision: UInt64
    ) -> SubtitleSegmentMergeProposal {
        return SubtitleSegmentMergeProposal(
            leftSegmentID: selectedSegmentIDs.first ?? anchorID,
            rightSegmentID: selectedSegmentIDs.last ?? anchorID,
            keepSegmentID: anchorID,
            coveredSegmentIDs: coveredSegmentIDs,
            selectedSegmentIDs: selectedSegmentIDs,
            draggedSegmentID: anchorID,
            target: target,
            proposedStartFrame: proposedStartFrame,
            proposedEndFrame: proposedEndFrame,
            presentation: .overwriteSweep,
            sourceRevision: sourceRevision
        )
    }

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
            proposal: resolution.proposal.flatMap { proposal(from: $0) },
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
