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
    func cancelSubtitleBoundaryDrag()
    func mergeSubtitleSegments(_ proposal: SubtitleSegmentMergeProposal, mergeStyle: SubtitleMergeStyle)
    func deleteCoveredSubtitleSegment(_ proposal: SubtitleSegmentMergeProposal)
    func deleteSubtitleMergeProposal(_ proposal: SubtitleSegmentMergeProposal)
    func mergeSubtitleSelection(_ selection: SubtitleSegmentSelectionActionState, mergeStyle: SubtitleMergeStyle)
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
    let onCancelSubtitleBoundaryDrag: () -> Void
    let onMergeSubtitleSegments: (SubtitleSegmentMergeProposal, SubtitleMergeStyle) -> Void
    let onOverwriteSubtitleMergeProposal: (SubtitleSegmentMergeProposal) -> Void
    let onDeleteSubtitleMergeProposal: (SubtitleSegmentMergeProposal) -> Void
    let onMergeSubtitleSelection: (SubtitleSegmentSelectionActionState, SubtitleMergeStyle) -> Void
    let onOverwriteSubtitleSelection: (SubtitleSegmentSelectionActionState) -> Void
    let onRequestSubtitleSelectionActionFromDrag: (SubtitleSegmentSelectionActionState) -> Void
    let onBeginSubtitleSelectionMove: (SubtitleSegmentSelectionActionState) -> Void
    let onUpdateSubtitleSelectionMove: (SubtitleSegmentSelectionActionState, Int) -> Void
    let onFinishSubtitleSelectionMove: (SubtitleSegmentSelectionActionState, Int) -> Void
    let onDeleteSubtitleSelection: (SubtitleSegmentSelectionActionState) -> Void
    let onBeginSubtitleSegmentMove: (UUID) -> Void
    let onFinishSubtitleSegmentMove: (UUID, Int) -> Void

    @MainActor
    static func make(router: EditorCanvasActionRouting) -> Self {
        Self(
            onCreateTemporaryVoiceInputSegment: { startFrame, endFrame in
                router.createTemporaryVoiceInputSegment(startFrame: startFrame, endFrame: endFrame)
            },
            onPresentVoiceInputSpeechSession: { segmentID in
                router.presentVoiceInputSpeechSession(for: segmentID)
            },
            onPresentVoiceInputLiveVADSession: {
                router.presentVoiceInputLiveVADSession()
            },
            onStartVoiceInputSpeechSession: {
                router.startVoiceInputSpeechSession()
            },
            onStopVoiceInputSpeechSession: {
                router.stopVoiceInputSpeechSession()
            },
            onConfirmVoiceInputSpeechSession: {
                router.confirmVoiceInputSpeechSession()
            },
            onCancelVoiceInputSpeechSession: {
                router.cancelVoiceInputSpeechSession()
            },
            onStartVoiceInputLiveVADSession: {
                router.startVoiceInputLiveVADSession()
            },
            onStopVoiceInputLiveVADSession: {
                router.stopVoiceInputLiveVADSession()
            },
            onCancelVoiceInputLiveVADSession: {
                router.cancelVoiceInputLiveVADSession()
            },
            onStartVoiceScriptAuthoring: {
                router.startVoiceScriptAuthoring()
            },
            onStopVoiceScriptAuthoring: {
                router.stopVoiceScriptAuthoring()
            },
            onSelectPreviousVoiceScriptSegment: {
                if ProductSurfaceGatingPolicy.voiceScriptNavigationTarget(for: router.surfaceMode) == .voiceScriptSegments {
                    router.selectAdjacentVoiceScriptSegment(direction: -1)
                } else {
                    router.selectAdjacentSubtitleSegment(direction: -1)
                }
            },
            onSelectNextVoiceScriptSegment: {
                if ProductSurfaceGatingPolicy.voiceScriptNavigationTarget(for: router.surfaceMode) == .voiceScriptSegments {
                    router.selectAdjacentVoiceScriptSegment(direction: 1)
                } else {
                    router.selectAdjacentSubtitleSegment(direction: 1)
                }
            },
            onRestartVoiceScriptRecording: {
                router.restartVoiceScriptRecordingFromSpecialArea()
            },
            onToggleVoiceScriptRecording: {
                router.toggleVoiceScriptRecordingFromSpecialArea()
            },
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
            onMergeSubtitleSegments: { proposal, mergeStyle in
                router.mergeSubtitleSegments(proposal, mergeStyle: mergeStyle)
            },
            onOverwriteSubtitleMergeProposal: { proposal in
                router.deleteCoveredSubtitleSegment(proposal)
            },
            onDeleteSubtitleMergeProposal: { proposal in
                router.deleteSubtitleMergeProposal(proposal)
            },
            onMergeSubtitleSelection: { selection, mergeStyle in
                router.mergeSubtitleSelection(selection, mergeStyle: mergeStyle)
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
extension ContentViewModel: EditorCanvasActionRouting {
    func startVoiceScriptAuthoring() {
        self.startVoiceScriptAuthoring(preferredSegmentID: nil)
    }
}
