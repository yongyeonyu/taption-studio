import Foundation

@MainActor
protocol TimelineSubtitleEditActionRouting: AnyObject {
    func beginSubtitleBoundaryDrag(
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior
    )
    func finishSubtitleBoundaryDrag(
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior,
        targetFrame: Int
    )
    func cancelSubtitleBoundaryDrag()
    func mergeSubtitleSegments(_ proposal: SubtitleSegmentMergeProposal)
    func deleteCoveredSubtitleSegment(_ proposal: SubtitleSegmentMergeProposal)
    func deleteSubtitleMergeProposal(_ proposal: SubtitleSegmentMergeProposal)
    func mergeSubtitleSelection(_ selection: SubtitleSegmentSelectionActionState)
    func overwriteSubtitleSelection(_ selection: SubtitleSegmentSelectionActionState)
    func requestSubtitleSelectionActionFromDrag(_ selection: SubtitleSegmentSelectionActionState)
    func beginSubtitleSelectionMove(_ selection: SubtitleSegmentSelectionActionState)
    func updateSubtitleSelectionMove(_ selection: SubtitleSegmentSelectionActionState, targetStartFrame: Int)
    func finishSubtitleSelectionMove(_ selection: SubtitleSegmentSelectionActionState, targetStartFrame: Int)
    func deleteSubtitleSelection(_ selection: SubtitleSegmentSelectionActionState)
    func beginSubtitleSegmentMove(segmentID: UUID)
    func finishSubtitleSegmentMove(segmentID: UUID, targetStartFrame: Int)
}

@MainActor
extension TimelineSubtitleEditActionRouting {
    func requestSubtitleSelectionActionFromDrag(_ selection: SubtitleSegmentSelectionActionState) {}
}

struct TimelineSubtitleEditActions {
    let onBeginSubtitleBoundaryDrag: (UUID, SubtitleBoundaryEdge, SubtitleBoundaryDragBehavior) -> Void
    let onFinishSubtitleBoundaryDrag: (UUID, SubtitleBoundaryEdge, SubtitleBoundaryDragBehavior, Int) -> Void
    let onCancelSubtitleBoundaryDrag: () -> Void
    let onMergeSubtitleSegments: (SubtitleSegmentMergeProposal) -> Void
    let onOverwriteSubtitleMergeProposal: (SubtitleSegmentMergeProposal) -> Void
    let onDeleteSubtitleMergeProposal: (SubtitleSegmentMergeProposal) -> Void
    let onMergeSubtitleSelection: (SubtitleSegmentSelectionActionState) -> Void
    let onOverwriteSubtitleSelection: (SubtitleSegmentSelectionActionState) -> Void
    let onRequestSubtitleSelectionActionFromDrag: (SubtitleSegmentSelectionActionState) -> Void
    let onBeginSubtitleSelectionMove: (SubtitleSegmentSelectionActionState) -> Void
    let onUpdateSubtitleSelectionMove: (SubtitleSegmentSelectionActionState, Int) -> Void
    let onFinishSubtitleSelectionMove: (SubtitleSegmentSelectionActionState, Int) -> Void
    let onDeleteSubtitleSelection: (SubtitleSegmentSelectionActionState) -> Void
    let onBeginSubtitleSegmentMove: (UUID) -> Void
    let onFinishSubtitleSegmentMove: (UUID, Int) -> Void

    @MainActor
    static func make(router: TimelineSubtitleEditActionRouting) -> Self {
        Self(
            onBeginSubtitleBoundaryDrag: { segmentID, edge, behavior in
                router.beginSubtitleBoundaryDrag(segmentID: segmentID, edge: edge, behavior: behavior)
            },
            onFinishSubtitleBoundaryDrag: { segmentID, edge, behavior, targetFrame in
                router.finishSubtitleBoundaryDrag(
                    segmentID: segmentID,
                    edge: edge,
                    behavior: behavior,
                    targetFrame: targetFrame
                )
            },
            onCancelSubtitleBoundaryDrag: {
                router.cancelSubtitleBoundaryDrag()
            },
            onMergeSubtitleSegments: { proposal in
                router.mergeSubtitleSegments(proposal)
            },
            onOverwriteSubtitleMergeProposal: { proposal in
                router.deleteCoveredSubtitleSegment(proposal)
            },
            onDeleteSubtitleMergeProposal: { proposal in
                router.deleteSubtitleMergeProposal(proposal)
            },
            onMergeSubtitleSelection: { selection in
                router.mergeSubtitleSelection(selection)
            },
            onOverwriteSubtitleSelection: { selection in
                router.overwriteSubtitleSelection(selection)
            },
            onRequestSubtitleSelectionActionFromDrag: { selection in
                router.requestSubtitleSelectionActionFromDrag(selection)
            },
            onBeginSubtitleSelectionMove: { selection in
                router.beginSubtitleSelectionMove(selection)
            },
            onUpdateSubtitleSelectionMove: { selection, targetStartFrame in
                router.updateSubtitleSelectionMove(selection, targetStartFrame: targetStartFrame)
            },
            onFinishSubtitleSelectionMove: { selection, targetStartFrame in
                router.finishSubtitleSelectionMove(selection, targetStartFrame: targetStartFrame)
            },
            onDeleteSubtitleSelection: { selection in
                router.deleteSubtitleSelection(selection)
            },
            onBeginSubtitleSegmentMove: { segmentID in
                router.beginSubtitleSegmentMove(segmentID: segmentID)
            },
            onFinishSubtitleSegmentMove: { segmentID, targetStartFrame in
                router.finishSubtitleSegmentMove(segmentID: segmentID, targetStartFrame: targetStartFrame)
            }
        )
    }
}

@MainActor
extension ContentViewModel: TimelineSubtitleEditActionRouting {}
