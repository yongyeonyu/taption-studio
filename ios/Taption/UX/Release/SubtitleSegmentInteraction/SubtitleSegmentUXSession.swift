import Foundation
import TaptionCoreEngine

enum SubtitleSegmentUXPhase: String, Equatable, Sendable {
    case trim
    case diamondMove
    case segmentMove
    case overwriteSweep
    case overwriteConfirmation
}

struct SubtitleSegmentUXSession: Equatable, Sendable {
    let packaged: PackagedSubtitleSegmentUXSession

    var id: UUID { packaged.id }
    var segmentID: UUID { packaged.segmentID }
    var sourceRevision: UInt64 { packaged.sourceRevision }

    init(
        id: UUID = UUID(),
        segmentID: UUID,
        phase: SubtitleSegmentUXPhase,
        sourceRange: SubtitleBoundaryFrameRange,
        sourceFrameRanges: [UUID: SubtitleBoundaryFrameRange],
        source: [SubtitleSegment]
    ) {
        let overwriteIndex = SubtitleOverwriteSweepIndex(
            source: source,
            segmentID: segmentID,
            sourceFrameRanges: sourceFrameRanges
        )
        packaged = PackagedSubtitleSegmentUXSession(
            id: id,
            segmentID: segmentID,
            phase: phase.packaged,
            sourceRange: SubtitleOverwriteSweepEngineIndex.packagedRange(sourceRange),
            sourceFrameRanges: sourceFrameRanges.mapValues(
                SubtitleOverwriteSweepEngineIndex.packagedRange
            ),
            overwriteIndex: overwriteIndex.packaged
        )
    }
}

private extension SubtitleSegmentUXPhase {
    var packaged: PackagedSubtitleSegmentUXPhase {
        switch self {
        case .trim: .trim
        case .diamondMove: .diamondMove
        case .segmentMove: .segmentMove
        case .overwriteSweep: .overwriteSweep
        case .overwriteConfirmation: .overwriteConfirmation
        }
    }
}
