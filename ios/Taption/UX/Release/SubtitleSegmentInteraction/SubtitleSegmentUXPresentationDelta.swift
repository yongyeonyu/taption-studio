import Foundation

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
}
