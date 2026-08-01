import Foundation

/// Facade for the protected subtitle-segment interaction contract.
/// Callers begin one session, publish frame deltas, then end into exactly one
/// commit plan. Confirmation remains a separate explicit owner decision.
struct SubtitleSegmentUXController: Sendable {
    private(set) var session: SubtitleSegmentUXSession?
    private(set) var latestDelta: SubtitleSegmentUXPresentationDelta?
    private var overwriteState = SubtitleOverwriteSweepState()

    mutating func begin(_ session: SubtitleSegmentUXSession) {
        self.session = session
        latestDelta = nil
        overwriteState.clear()
    }

    @discardableResult
    mutating func updateOverwriteSweep(
        targetRange: SubtitleBoundaryFrameRange
    ) -> SubtitleOverwriteSweepResolution {
        guard let session,
              session.phase == .overwriteSweep else {
            latestDelta = nil
            return .empty
        }
        let resolution = SubtitleOverwriteSweepResolver.update(
            index: session.overwriteIndex,
            state: &overwriteState,
            targetRange: targetRange
        )
        latestDelta = overwritePresentationDelta(
            session: session,
            targetRange: targetRange,
            resolution: resolution
        )
        return resolution
    }

    mutating func endOverwriteSweep(
        targetRange: SubtitleBoundaryFrameRange
    ) -> SubtitleSegmentUXCommitPlan? {
        guard let session else { return nil }
        let resolution = SubtitleOverwriteSweepResolver.finish(
            index: session.overwriteIndex,
            state: &overwriteState,
            targetRange: targetRange
        )
        latestDelta = overwritePresentationDelta(
            session: session,
            targetRange: targetRange,
            resolution: resolution
        )
        defer { self.session = nil }
        guard targetRange != session.sourceRange else {
            return .unchanged(
                segmentID: session.segmentID,
                sourceRevision: session.sourceRevision
            )
        }
        if let proposal = resolution.proposal {
            return .requestOverwriteConfirmation(
                proposal: proposal,
                dashedBoundaryFrames: resolution.crossedBoundaryFrames,
                sourceRevision: session.sourceRevision
            )
        }
        return .applyMove(
            segmentID: session.segmentID,
            targetRange: targetRange,
            sourceRevision: session.sourceRevision
        )
    }

    mutating func cancel() {
        session = nil
        latestDelta = nil
        overwriteState.clear()
    }

    private func overwritePresentationDelta(
        session: SubtitleSegmentUXSession,
        targetRange: SubtitleBoundaryFrameRange,
        resolution: SubtitleOverwriteSweepResolution
    ) -> SubtitleSegmentUXPresentationDelta {
        SubtitleSegmentUXPresentationDelta(
            phase: .overwriteSweep,
            frameRanges: [session.segmentID: targetRange],
            sourceGhostFrameRanges: [session.segmentID: session.sourceRange],
            sharpSegmentIDs: [session.segmentID],
            dimmedSegmentIDs: overwriteState.crossedSegmentIDSet,
            dashedBoundaryFrames: resolution.crossedBoundaryFrames,
            addedDimmedSegmentIDs: overwriteState.addedSegmentIDs,
            removedDimmedSegmentIDs: overwriteState.removedSegmentIDs,
            addedDashedBoundaryFrames: overwriteState.addedBoundaryFrames,
            removedDashedBoundaryFrames: overwriteState.removedBoundaryFrames
        )
    }
}
