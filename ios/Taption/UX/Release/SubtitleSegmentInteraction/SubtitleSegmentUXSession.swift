import Foundation

enum SubtitleSegmentUXPhase: String, Equatable, Sendable {
    case trim
    case diamondMove
    case segmentMove
    case overwriteSweep
    case overwriteConfirmation
}

struct SubtitleSegmentUXSession: Equatable, Sendable {
    let id: UUID
    let segmentID: UUID
    let phase: SubtitleSegmentUXPhase
    let sourceRevision: UInt64
    let sourceRange: SubtitleBoundaryFrameRange
    let sourceFrameRanges: [UUID: SubtitleBoundaryFrameRange]
    let overwriteIndex: SubtitleOverwriteSweepIndex

    init(
        id: UUID = UUID(),
        segmentID: UUID,
        phase: SubtitleSegmentUXPhase,
        sourceRange: SubtitleBoundaryFrameRange,
        sourceFrameRanges: [UUID: SubtitleBoundaryFrameRange],
        source: [SubtitleSegment]
    ) {
        self.id = id
        self.segmentID = segmentID
        self.phase = phase
        self.sourceRange = sourceRange
        self.sourceFrameRanges = sourceFrameRanges
        let overwriteIndex = SubtitleOverwriteSweepIndex(
            source: source,
            segmentID: segmentID,
            sourceFrameRanges: sourceFrameRanges
        )
        self.overwriteIndex = overwriteIndex
        sourceRevision = overwriteIndex.sourceRevision
    }
}
