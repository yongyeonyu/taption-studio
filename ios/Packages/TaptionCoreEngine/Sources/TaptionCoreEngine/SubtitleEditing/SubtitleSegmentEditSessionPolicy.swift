import Foundation

public enum PackagedSubtitleSegmentUXPhase: String, Equatable, Sendable {
    case trim
    case diamondMove
    case segmentMove
    case overwriteSweep
    case overwriteConfirmation
}

public struct PackagedSubtitleSegmentUXSession: Equatable, Sendable {
    public let id: UUID
    public let segmentID: UUID
    public let phase: PackagedSubtitleSegmentUXPhase
    public let sourceRevision: UInt64
    public let sourceRange: PackagedSubtitleSegmentFrameRange
    public let sourceFrameRanges: [UUID: PackagedSubtitleSegmentFrameRange]
    public let overwriteIndex: PackagedSubtitleOverwriteSweepIndex

    public init(
        id: UUID = UUID(),
        segmentID: UUID,
        phase: PackagedSubtitleSegmentUXPhase,
        sourceRange: PackagedSubtitleSegmentFrameRange,
        sourceFrameRanges: [UUID: PackagedSubtitleSegmentFrameRange],
        overwriteIndex: PackagedSubtitleOverwriteSweepIndex
    ) {
        self.id = id
        self.segmentID = segmentID
        self.phase = phase
        self.sourceRange = sourceRange
        self.sourceFrameRanges = sourceFrameRanges
        self.overwriteIndex = overwriteIndex
        sourceRevision = overwriteIndex.sourceRevision
    }
}

public struct PackagedSubtitleSegmentUXPresentationDelta: Equatable, Sendable {
    public let phase: PackagedSubtitleSegmentUXPhase
    public let frameRanges: [UUID: PackagedSubtitleSegmentFrameRange]
    public let sourceGhostFrameRanges: [UUID: PackagedSubtitleSegmentFrameRange]
    public let sharpSegmentIDs: Set<UUID>
    public let dimmedSegmentIDs: Set<UUID>
    public let dashedBoundaryFrames: [Int]
    public let addedDimmedSegmentIDs: [UUID]
    public let removedDimmedSegmentIDs: [UUID]
    public let addedDashedBoundaryFrames: [Int]
    public let removedDashedBoundaryFrames: [Int]
}

public enum PackagedSubtitleSegmentUXCommitPlan: Equatable, Sendable {
    case unchanged(segmentID: UUID, sourceRevision: UInt64)
    case applyMove(
        segmentID: UUID,
        targetRange: PackagedSubtitleSegmentFrameRange,
        sourceRevision: UInt64
    )
    case requestOverwriteConfirmation(
        proposal: PackagedSubtitleOverwriteSweepProposal,
        dashedBoundaryFrames: [Int],
        sourceRevision: UInt64
    )
}

/// Timer-, UI- and document-free state machine for one protected subtitle
/// segment interaction.
public struct PackagedSubtitleSegmentUXController: Sendable {
    public private(set) var session: PackagedSubtitleSegmentUXSession?
    public private(set) var latestDelta: PackagedSubtitleSegmentUXPresentationDelta?
    private var overwriteState = PackagedSubtitleOverwriteSweepState()

    public init() {}

    public mutating func begin(_ session: PackagedSubtitleSegmentUXSession) {
        self.session = session
        latestDelta = nil
        overwriteState.clear()
    }

    @discardableResult
    public mutating func updateOverwriteSweep(
        targetRange: PackagedSubtitleSegmentFrameRange
    ) -> PackagedSubtitleOverwriteSweepResolution {
        guard let session,
              session.phase == .overwriteSweep else {
            latestDelta = nil
            return .empty
        }
        let resolution = PackagedSubtitleOverwriteSweepPolicy.update(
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

    public mutating func endOverwriteSweep(
        targetRange: PackagedSubtitleSegmentFrameRange
    ) -> PackagedSubtitleSegmentUXCommitPlan? {
        guard let session else { return nil }
        let resolution = PackagedSubtitleOverwriteSweepPolicy.finish(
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

    public mutating func cancel() {
        session = nil
        latestDelta = nil
        overwriteState.clear()
    }

    private func overwritePresentationDelta(
        session: PackagedSubtitleSegmentUXSession,
        targetRange: PackagedSubtitleSegmentFrameRange,
        resolution: PackagedSubtitleOverwriteSweepResolution
    ) -> PackagedSubtitleSegmentUXPresentationDelta {
        PackagedSubtitleSegmentUXPresentationDelta(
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
