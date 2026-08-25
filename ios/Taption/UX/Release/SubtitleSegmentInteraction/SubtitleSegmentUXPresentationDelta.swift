import Foundation
import TaptionCoreEngine

/// O(changed subtitle count) payload consumed by the retained presentation.
/// It never contains a whole-document snapshot.
struct SubtitleSegmentUXPresentationDelta: Equatable, Sendable {
    let phase: SubtitleSegmentUXPhase
    let frameRanges: [UUID: SubtitleBoundaryFrameRange]
    let sourceGhostFrameRanges: [UUID: SubtitleBoundaryFrameRange]
    let sharpSegmentIDs: Set<UUID>
    let dimmedSegmentIDs: Set<UUID>
    let dashedBoundaryFrames: [Int]
    let addedDimmedSegmentIDs: [UUID]
    let removedDimmedSegmentIDs: [UUID]
    let addedDashedBoundaryFrames: [Int]
    let removedDashedBoundaryFrames: [Int]

    private init(
        phase: SubtitleSegmentUXPhase,
        frameRanges: [UUID: SubtitleBoundaryFrameRange],
        sourceGhostFrameRanges: [UUID: SubtitleBoundaryFrameRange],
        sharpSegmentIDs: Set<UUID>,
        dimmedSegmentIDs: Set<UUID>,
        dashedBoundaryFrames: [Int],
        addedDimmedSegmentIDs: [UUID],
        removedDimmedSegmentIDs: [UUID],
        addedDashedBoundaryFrames: [Int],
        removedDashedBoundaryFrames: [Int]
    ) {
        self.phase = phase
        self.frameRanges = frameRanges
        self.sourceGhostFrameRanges = sourceGhostFrameRanges
        self.sharpSegmentIDs = sharpSegmentIDs
        self.dimmedSegmentIDs = dimmedSegmentIDs
        self.dashedBoundaryFrames = dashedBoundaryFrames
        self.addedDimmedSegmentIDs = addedDimmedSegmentIDs
        self.removedDimmedSegmentIDs = removedDimmedSegmentIDs
        self.addedDashedBoundaryFrames = addedDashedBoundaryFrames
        self.removedDashedBoundaryFrames = removedDashedBoundaryFrames
    }

    static let empty = SubtitleSegmentUXPresentationDelta(
        phase: .segmentMove,
        frameRanges: [:],
        sourceGhostFrameRanges: [:],
        sharpSegmentIDs: [],
        dimmedSegmentIDs: [],
        dashedBoundaryFrames: [],
        addedDimmedSegmentIDs: [],
        removedDimmedSegmentIDs: [],
        addedDashedBoundaryFrames: [],
        removedDashedBoundaryFrames: []
    )

    init(_ packaged: PackagedSubtitleSegmentUXPresentationDelta) {
        phase = switch packaged.phase {
        case .trim: .trim
        case .diamondMove: .diamondMove
        case .segmentMove: .segmentMove
        case .overwriteSweep: .overwriteSweep
        case .overwriteConfirmation: .overwriteConfirmation
        }
        frameRanges = packaged.frameRanges.mapValues(Self.appRange)
        sourceGhostFrameRanges = packaged.sourceGhostFrameRanges.mapValues(Self.appRange)
        sharpSegmentIDs = packaged.sharpSegmentIDs
        dimmedSegmentIDs = packaged.dimmedSegmentIDs
        dashedBoundaryFrames = packaged.dashedBoundaryFrames
        addedDimmedSegmentIDs = packaged.addedDimmedSegmentIDs
        removedDimmedSegmentIDs = packaged.removedDimmedSegmentIDs
        addedDashedBoundaryFrames = packaged.addedDashedBoundaryFrames
        removedDashedBoundaryFrames = packaged.removedDashedBoundaryFrames
    }

    private static func appRange(
        _ range: PackagedSubtitleSegmentFrameRange
    ) -> SubtitleBoundaryFrameRange {
        SubtitleBoundaryFrameRange(
            startFrame: range.startFrame,
            endFrame: range.endFrame
        )
    }
}
