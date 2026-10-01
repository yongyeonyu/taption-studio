import Foundation

@MainActor
protocol VoiceInputSessionActionRouting: AnyObject {
    var surfaceMode: ProductSurfaceMode { get }
    func createTemporaryVoiceInputSegment(startFrame: Int, endFrame: Int) -> Bool
    func presentVoiceInputSpeechSession(for segmentID: UUID)
    func presentVoiceInputLiveVADSession()
    func startVoiceInputSpeechSession()
    func stopVoiceInputSpeechSession()
    func confirmVoiceInputSpeechSession()
    func cancelVoiceInputSpeechSession()
    func startVoiceInputLiveVADSession()
    func stopVoiceInputLiveVADSession()
    func cancelVoiceInputLiveVADSession()
    func startVoiceScriptAuthoring()
    func stopVoiceScriptAuthoring()
    func selectAdjacentVoiceScriptSegment(direction: Int)
    func selectAdjacentSubtitleSegment(direction: Int)
    func restartVoiceScriptRecordingFromSpecialArea()
    func toggleVoiceScriptRecordingFromSpecialArea()
}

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
    func applySubtitleSegmentUXCommitPlan(
        _ plan: SubtitleSegmentUXCommitPlan,
        edge: SubtitleBoundaryEdge
    )
    func cancelSubtitleBoundaryDrag()
    func mergeSubtitleSegments(_ proposal: SubtitleSegmentMergeProposal, mergeStyle: SubtitleMergeStyle)
    func deleteCoveredSubtitleSegment(_ proposal: SubtitleSegmentMergeProposal)
    func deleteSubtitleMergeProposal(_ proposal: SubtitleSegmentMergeProposal)
    func mergeSubtitleSelection(_ selection: SubtitleSegmentSelectionActionState, mergeStyle: SubtitleMergeStyle)
    func overwriteSubtitleSelection(_ selection: SubtitleSegmentSelectionActionState)
    func requestSubtitleSelectionActionFromDrag(_ selection: SubtitleSegmentSelectionActionState)
    func beginSubtitleSelectionMove(_ selection: SubtitleSegmentSelectionActionState)
    func finishSubtitleSelectionMove(_ selection: SubtitleSegmentSelectionActionState, targetStartFrame: Int)
    func deleteSubtitleSelection(_ selection: SubtitleSegmentSelectionActionState)
    func beginSubtitleSegmentMove(segmentID: UUID)
    func finishSubtitleSegmentMove(
        segmentID: UUID,
        targetStartFrame: Int
    ) -> Int?
    func cancelSubtitleSegmentMove(segmentID: UUID)
}

@MainActor
extension TimelineSubtitleEditActionRouting {
    func requestSubtitleSelectionActionFromDrag(_ selection: SubtitleSegmentSelectionActionState) {}
}

@MainActor
protocol EditorCanvasActionRouting: VoiceInputSessionActionRouting, TimelineSubtitleEditActionRouting {}

struct EditorCanvasActions {
    let onCreateTemporaryVoiceInputSegment: (Int, Int) -> Bool
    let onPresentVoiceInputSpeechSession: (UUID) -> Void
    let onPresentVoiceInputLiveVADSession: () -> Void
    let onStartVoiceInputSpeechSession: () -> Void
    let onStopVoiceInputSpeechSession: () -> Void
    let onConfirmVoiceInputSpeechSession: () -> Void
    let onCancelVoiceInputSpeechSession: () -> Void
    let onStartVoiceInputLiveVADSession: () -> Void
    let onStopVoiceInputLiveVADSession: () -> Void
    let onCancelVoiceInputLiveVADSession: () -> Void
    let onStartVoiceScriptAuthoring: () -> Void
    let onStopVoiceScriptAuthoring: () -> Void
    let onSelectPreviousVoiceScriptSegment: () -> Void
    let onSelectNextVoiceScriptSegment: () -> Void
    let onRestartVoiceScriptRecording: () -> Void
    let onToggleVoiceScriptRecording: () -> Void
    let onBeginSubtitleBoundaryDrag: (UUID, SubtitleBoundaryEdge, SubtitleBoundaryDragBehavior) -> Void
    let onFinishSubtitleBoundaryDrag: (UUID, SubtitleBoundaryEdge, SubtitleBoundaryDragBehavior, Int) -> Void
    let onApplySubtitleSegmentUXCommitPlan:
        (SubtitleSegmentUXCommitPlan, SubtitleBoundaryEdge) -> Void
    let onCancelSubtitleBoundaryDrag: () -> Void
    let onMergeSubtitleSegments: (SubtitleSegmentMergeProposal, SubtitleMergeStyle) -> Void
    let onOverwriteSubtitleMergeProposal: (SubtitleSegmentMergeProposal) -> Void
    let onDeleteSubtitleMergeProposal: (SubtitleSegmentMergeProposal) -> Void
    let onMergeSubtitleSelection: (SubtitleSegmentSelectionActionState, SubtitleMergeStyle) -> Void
    let onOverwriteSubtitleSelection: (SubtitleSegmentSelectionActionState) -> Void
    let onRequestSubtitleSelectionActionFromDrag: (SubtitleSegmentSelectionActionState) -> Void
    let onBeginSubtitleSelectionMove: (SubtitleSegmentSelectionActionState) -> Void
    let onFinishSubtitleSelectionMove: (SubtitleSegmentSelectionActionState, Int) -> Void
    let onDeleteSubtitleSelection: (SubtitleSegmentSelectionActionState) -> Void
    let onBeginSubtitleSegmentMove: (UUID) -> Void
    let onFinishSubtitleSegmentMove: (UUID, Int) -> Int?
    let onCancelSubtitleSegmentMove: (UUID) -> Void

    @MainActor
    static func make(router: EditorCanvasActionRouting, canEdit: @escaping () -> Bool = { true }) -> Self {
        Self(
            onCreateTemporaryVoiceInputSegment: { startFrame, endFrame in
                guard canEdit() else { return false }
                return router.createTemporaryVoiceInputSegment(startFrame: startFrame, endFrame: endFrame)
            },
            onPresentVoiceInputSpeechSession: { segmentID in
                guard canEdit() else { return }
                router.presentVoiceInputSpeechSession(for: segmentID)
            },
            onPresentVoiceInputLiveVADSession: {
                guard canEdit() else { return }
                router.presentVoiceInputLiveVADSession()
            },
            onStartVoiceInputSpeechSession: {
                guard canEdit() else { return }
                router.startVoiceInputSpeechSession()
            },
            onStopVoiceInputSpeechSession: {
                router.stopVoiceInputSpeechSession()
            },
            onConfirmVoiceInputSpeechSession: {
                guard canEdit() else { return }
                router.confirmVoiceInputSpeechSession()
            },
            onCancelVoiceInputSpeechSession: {
                router.cancelVoiceInputSpeechSession()
            },
            onStartVoiceInputLiveVADSession: {
                guard canEdit() else { return }
                router.startVoiceInputLiveVADSession()
            },
            onStopVoiceInputLiveVADSession: {
                router.stopVoiceInputLiveVADSession()
            },
            onCancelVoiceInputLiveVADSession: {
                router.cancelVoiceInputLiveVADSession()
            },
            onStartVoiceScriptAuthoring: {
                guard canEdit() else { return }
                router.startVoiceScriptAuthoring()
            },
            onStopVoiceScriptAuthoring: {
                router.stopVoiceScriptAuthoring()
            },
            onSelectPreviousVoiceScriptSegment: {
                if router.surfaceMode == .beta {
                    router.selectAdjacentVoiceScriptSegment(direction: -1)
                } else {
                    router.selectAdjacentSubtitleSegment(direction: -1)
                }
            },
            onSelectNextVoiceScriptSegment: {
                if router.surfaceMode == .beta {
                    router.selectAdjacentVoiceScriptSegment(direction: 1)
                } else {
                    router.selectAdjacentSubtitleSegment(direction: 1)
                }
            },
            onRestartVoiceScriptRecording: {
                guard canEdit() else { return }
                router.restartVoiceScriptRecordingFromSpecialArea()
            },
            onToggleVoiceScriptRecording: {
                guard canEdit() else { return }
                router.toggleVoiceScriptRecordingFromSpecialArea()
            },
            onBeginSubtitleBoundaryDrag: { segmentID, edge, behavior in
                guard canEdit() else { return }
                router.beginSubtitleBoundaryDrag(segmentID: segmentID, edge: edge, behavior: behavior)
            },
            onFinishSubtitleBoundaryDrag: { segmentID, edge, behavior, targetFrame in
                guard canEdit() else { return }
                router.finishSubtitleBoundaryDrag(
                    segmentID: segmentID,
                    edge: edge,
                    behavior: behavior,
                    targetFrame: targetFrame
                )
            },
            onApplySubtitleSegmentUXCommitPlan: { plan, edge in
                guard canEdit() else { return }
                router.applySubtitleSegmentUXCommitPlan(plan, edge: edge)
            },
            onCancelSubtitleBoundaryDrag: {
                router.cancelSubtitleBoundaryDrag()
            },
            onMergeSubtitleSegments: { proposal, mergeStyle in
                guard canEdit() else { return }
                router.mergeSubtitleSegments(proposal, mergeStyle: mergeStyle)
            },
            onOverwriteSubtitleMergeProposal: { proposal in
                guard canEdit() else { return }
                router.deleteCoveredSubtitleSegment(proposal)
            },
            onDeleteSubtitleMergeProposal: { proposal in
                guard canEdit() else { return }
                router.deleteSubtitleMergeProposal(proposal)
            },
            onMergeSubtitleSelection: { selection, mergeStyle in
                guard canEdit() else { return }
                router.mergeSubtitleSelection(selection, mergeStyle: mergeStyle)
            },
            onOverwriteSubtitleSelection: { selection in
                guard canEdit() else { return }
                router.overwriteSubtitleSelection(selection)
            },
            onRequestSubtitleSelectionActionFromDrag: { selection in
                guard canEdit() else { return }
                router.requestSubtitleSelectionActionFromDrag(selection)
            },
            onBeginSubtitleSelectionMove: { selection in
                guard canEdit() else { return }
                router.beginSubtitleSelectionMove(selection)
            },
            onFinishSubtitleSelectionMove: { selection, targetStartFrame in
                guard canEdit() else { return }
                router.finishSubtitleSelectionMove(selection, targetStartFrame: targetStartFrame)
            },
            onDeleteSubtitleSelection: { selection in
                guard canEdit() else { return }
                router.deleteSubtitleSelection(selection)
            },
            onBeginSubtitleSegmentMove: { segmentID in
                guard canEdit() else { return }
                router.beginSubtitleSegmentMove(segmentID: segmentID)
            },
            onFinishSubtitleSegmentMove: { segmentID, targetStartFrame in
                guard canEdit() else { return nil }
                return router.finishSubtitleSegmentMove(segmentID: segmentID, targetStartFrame: targetStartFrame)
            },
            onCancelSubtitleSegmentMove: { segmentID in
                router.cancelSubtitleSegmentMove(segmentID: segmentID)
            }
        )
    }
}

@MainActor
extension ContentViewModel: EditorCanvasActionRouting {
    func startVoiceScriptAuthoring() {
        self.startVoiceScriptAuthoring(preferredSegmentID: nil)
    }
}
