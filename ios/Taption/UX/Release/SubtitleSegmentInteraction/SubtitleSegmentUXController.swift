import Foundation
import TaptionCoreEngine

/// Thin app adapter for the package-owned subtitle-segment interaction state
/// machine. Only app proposal and frame-range conversion remains here.
struct SubtitleSegmentUXController: Sendable {
    private(set) var session: SubtitleSegmentUXSession?
    private(set) var latestDelta: SubtitleSegmentUXPresentationDelta?
    private var packaged = PackagedSubtitleSegmentUXController()

    mutating func begin(_ session: SubtitleSegmentUXSession) {
        self.session = session
        latestDelta = nil
        packaged.begin(session.packaged)
    }

    @discardableResult
    mutating func updateOverwriteSweep(
        targetRange: SubtitleBoundaryFrameRange
    ) -> SubtitleOverwriteSweepResolution {
        let resolution = packaged.updateOverwriteSweep(
            targetRange: SubtitleOverwriteSweepEngineIndex.packagedRange(targetRange)
        )
        latestDelta = packaged.latestDelta.map(SubtitleSegmentUXPresentationDelta.init)
        return SubtitleOverwriteSweepResolver.map(resolution)
    }

    mutating func endOverwriteSweep(
        targetRange: SubtitleBoundaryFrameRange
    ) -> SubtitleSegmentUXCommitPlan? {
        guard let plan = packaged.endOverwriteSweep(
            targetRange: SubtitleOverwriteSweepEngineIndex.packagedRange(targetRange)
        ) else { return nil }
        latestDelta = packaged.latestDelta.map(SubtitleSegmentUXPresentationDelta.init)
        session = nil
        switch plan {
        case let .unchanged(segmentID, sourceRevision):
            return .unchanged(
                segmentID: segmentID,
                sourceRevision: sourceRevision
            )
        case let .applyMove(segmentID, targetRange, sourceRevision):
            return .applyMove(
                segmentID: segmentID,
                targetRange: SubtitleBoundaryFrameRange(
                    startFrame: targetRange.startFrame,
                    endFrame: targetRange.endFrame
                ),
                sourceRevision: sourceRevision
            )
        case let .requestOverwriteConfirmation(
            proposal,
            dashedBoundaryFrames,
            sourceRevision
        ):
            guard let appProposal = SubtitleOverwriteSweepResolver.proposal(
                from: proposal
            ) else { return nil }
            return .requestOverwriteConfirmation(
                proposal: appProposal,
                dashedBoundaryFrames: dashedBoundaryFrames,
                sourceRevision: sourceRevision
            )
        }
    }

    mutating func cancel() {
        packaged.cancel()
        session = nil
        latestDelta = nil
    }
}
