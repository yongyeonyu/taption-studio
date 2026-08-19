import Foundation
import Testing
@testable import Taption

@MainActor
private final class EditorCanvasActionRouterProbe: EditorCanvasActionRouting {
    var surfaceMode: ProductSurfaceMode = .release
    var createdTemporarySegmentArgs: (Int, Int)?
    var shouldCreateTemporarySegment = true
    var presentedSpeechSessionSegmentID: UUID?
    var didPresentLiveVADSession = false
    var didStartSpeechSession = false
    var didStopSpeechSession = false
    var didConfirmSpeechSession = false
    var didCancelSpeechSession = false
    var didStartLiveVADSession = false
    var didStopLiveVADSession = false
    var didCancelLiveVADSession = false
    var didStartVoiceScriptAuthoring = false
    var didStopVoiceScriptAuthoring = false
    var selectedVoiceScriptDirection: Int?
    var selectedSubtitleDirection: Int?
    var didRestartVoiceScriptRecording = false
    var didToggleVoiceScriptRecording = false
    var beganBoundaryDrag: (UUID, SubtitleBoundaryEdge, SubtitleBoundaryDragBehavior)?
    var finishedBoundaryDrag: (UUID, SubtitleBoundaryEdge, SubtitleBoundaryDragBehavior, Int)?
    var appliedSubtitleSegmentUXCommitPlan: (SubtitleSegmentUXCommitPlan, SubtitleBoundaryEdge)?
    var didCancelBoundaryDrag = false
    var mergedProposal: SubtitleSegmentMergeProposal?
    var overwrittenProposal: SubtitleSegmentMergeProposal?
    var deletedProposal: SubtitleSegmentMergeProposal?
    var mergedSelection: SubtitleSegmentSelectionActionState?
    var overwrittenSelection: SubtitleSegmentSelectionActionState?
    var requestedSelectionFromDrag: SubtitleSegmentSelectionActionState?
    var beganSelectionMove: SubtitleSegmentSelectionActionState?
    var finishedSelectionMove: (SubtitleSegmentSelectionActionState, Int)?
    var deletedSelection: SubtitleSegmentSelectionActionState?
    var beganSegmentMoveID: UUID?
    var finishedSegmentMove: (UUID, Int)?
    var cancelledSegmentMoveID: UUID?

    func createTemporaryVoiceInputSegment(startFrame: Int, endFrame: Int) -> Bool {
        createdTemporarySegmentArgs = (startFrame, endFrame)
        return shouldCreateTemporarySegment
    }

    func presentVoiceInputSpeechSession(for segmentID: UUID) {
        presentedSpeechSessionSegmentID = segmentID
    }

    func presentVoiceInputLiveVADSession() {
        didPresentLiveVADSession = true
    }

    func startVoiceInputSpeechSession() {
        didStartSpeechSession = true
    }

    func stopVoiceInputSpeechSession() {
        didStopSpeechSession = true
    }

    func confirmVoiceInputSpeechSession() {
        didConfirmSpeechSession = true
    }

    func cancelVoiceInputSpeechSession() {
        didCancelSpeechSession = true
    }

    func startVoiceInputLiveVADSession() {
        didStartLiveVADSession = true
    }

    func stopVoiceInputLiveVADSession() {
        didStopLiveVADSession = true
    }

    func cancelVoiceInputLiveVADSession() {
        didCancelLiveVADSession = true
    }

    func startVoiceScriptAuthoring() {
        didStartVoiceScriptAuthoring = true
    }

    func stopVoiceScriptAuthoring() {
        didStopVoiceScriptAuthoring = true
    }

    func selectAdjacentVoiceScriptSegment(direction: Int) {
        selectedVoiceScriptDirection = direction
    }

    func selectAdjacentSubtitleSegment(direction: Int) {
        selectedSubtitleDirection = direction
    }

    func restartVoiceScriptRecordingFromSpecialArea() {
        didRestartVoiceScriptRecording = true
    }

    func toggleVoiceScriptRecordingFromSpecialArea() {
        didToggleVoiceScriptRecording = true
    }

    func beginSubtitleBoundaryDrag(segmentID: UUID, edge: SubtitleBoundaryEdge, behavior: SubtitleBoundaryDragBehavior) {
        beganBoundaryDrag = (segmentID, edge, behavior)
    }

    func finishSubtitleBoundaryDrag(segmentID: UUID, edge: SubtitleBoundaryEdge, behavior: SubtitleBoundaryDragBehavior, targetFrame: Int) {
        finishedBoundaryDrag = (segmentID, edge, behavior, targetFrame)
    }

    func applySubtitleSegmentUXCommitPlan(
        _ plan: SubtitleSegmentUXCommitPlan,
        edge: SubtitleBoundaryEdge
    ) {
        appliedSubtitleSegmentUXCommitPlan = (plan, edge)
    }

    func cancelSubtitleBoundaryDrag() {
        didCancelBoundaryDrag = true
    }

    func mergeSubtitleSegments(_ proposal: SubtitleSegmentMergeProposal, mergeStyle: SubtitleMergeStyle) {
        mergedProposal = proposal
    }

    func deleteCoveredSubtitleSegment(_ proposal: SubtitleSegmentMergeProposal) {
        overwrittenProposal = proposal
    }

    func deleteSubtitleMergeProposal(_ proposal: SubtitleSegmentMergeProposal) {
        deletedProposal = proposal
    }

    func mergeSubtitleSelection(_ selection: SubtitleSegmentSelectionActionState, mergeStyle: SubtitleMergeStyle) {
        mergedSelection = selection
    }

    func overwriteSubtitleSelection(_ selection: SubtitleSegmentSelectionActionState) {
        overwrittenSelection = selection
    }

    func requestSubtitleSelectionActionFromDrag(_ selection: SubtitleSegmentSelectionActionState) {
        requestedSelectionFromDrag = selection
    }

    func beginSubtitleSelectionMove(_ selection: SubtitleSegmentSelectionActionState) {
        beganSelectionMove = selection
    }

    func finishSubtitleSelectionMove(_ selection: SubtitleSegmentSelectionActionState, targetStartFrame: Int) {
        finishedSelectionMove = (selection, targetStartFrame)
    }

    func deleteSubtitleSelection(_ selection: SubtitleSegmentSelectionActionState) {
        deletedSelection = selection
    }

    func beginSubtitleSegmentMove(segmentID: UUID) {
        beganSegmentMoveID = segmentID
    }

    func finishSubtitleSegmentMove(
        segmentID: UUID,
        targetStartFrame: Int
    ) -> Int? {
        finishedSegmentMove = (segmentID, targetStartFrame)
        return targetStartFrame
    }

    func cancelSubtitleSegmentMove(segmentID: UUID) {
        cancelledSegmentMoveID = segmentID
    }
}

@MainActor
struct EditorCanvasActionsTests {
    @Test func timelineSurfaceRoutesPreserveLayoutSpecificEditingContracts() {
        let embedded = EditorTimelineSurfaceRoute.embeddedWidget
        #expect(embedded.showsEmbeddedTouchControls)
        #expect(!embedded.includesRetainedSoftwareKeyboardContext)
        #expect(!embedded.hostsEditModeSubtitleOverlayEditor)
        #expect(embedded.commitsActiveEditingSessionOnDismiss)
        #expect(embedded.returnCommitSource == "return_key_embedded_timeline")

        let landscape = EditorTimelineSurfaceRoute.landscapeEditing
        #expect(!landscape.showsEmbeddedTouchControls)
        #expect(landscape.includesRetainedSoftwareKeyboardContext)
        #expect(landscape.hostsEditModeSubtitleOverlayEditor)
        #expect(!landscape.commitsActiveEditingSessionOnDismiss)
        #expect(landscape.returnCommitSource == "return_key_timeline")
    }

    @Test func forwardsVoiceInputActionsToRouter() {
        let router = EditorCanvasActionRouterProbe()
        let actions = EditorCanvasActions.make(router: router)
        let segmentID = UUID()

        let created = actions.onCreateTemporaryVoiceInputSegment(10, 20)
        actions.onPresentVoiceInputSpeechSession(segmentID)
        actions.onPresentVoiceInputLiveVADSession()
        actions.onStartVoiceInputSpeechSession()
        actions.onStopVoiceInputSpeechSession()
        actions.onConfirmVoiceInputSpeechSession()
        actions.onCancelVoiceInputSpeechSession()
        actions.onStartVoiceInputLiveVADSession()
        actions.onStopVoiceInputLiveVADSession()
        actions.onCancelVoiceInputLiveVADSession()
        actions.onStartVoiceScriptAuthoring()
        actions.onStopVoiceScriptAuthoring()
        actions.onRestartVoiceScriptRecording()
        actions.onToggleVoiceScriptRecording()

        #expect(created)
        #expect(router.createdTemporarySegmentArgs?.0 == 10)
        #expect(router.createdTemporarySegmentArgs?.1 == 20)
        #expect(router.presentedSpeechSessionSegmentID == segmentID)
        #expect(router.didPresentLiveVADSession)
        #expect(router.didStartSpeechSession)
        #expect(router.didStopSpeechSession)
        #expect(router.didConfirmSpeechSession)
        #expect(router.didCancelSpeechSession)
        #expect(router.didStartLiveVADSession)
        #expect(router.didStopLiveVADSession)
        #expect(router.didCancelLiveVADSession)
        #expect(router.didStartVoiceScriptAuthoring)
        #expect(router.didStopVoiceScriptAuthoring)
        #expect(router.didRestartVoiceScriptRecording)
        #expect(router.didToggleVoiceScriptRecording)
    }

    @Test func voiceScriptNavigationUsesVoiceScriptTargetsInBetaMode() {
        let router = EditorCanvasActionRouterProbe()
        router.surfaceMode = .beta
        let actions = EditorCanvasActions.make(router: router)

        actions.onSelectPreviousVoiceScriptSegment()
        actions.onSelectNextVoiceScriptSegment()

        #expect(router.selectedVoiceScriptDirection == 1)
        #expect(router.selectedSubtitleDirection == nil)
    }

    @Test func voiceScriptNavigationFallsBackToSubtitleTargetsOutsideBetaMode() {
        let router = EditorCanvasActionRouterProbe()
        router.surfaceMode = .release
        let actions = EditorCanvasActions.make(router: router)

        actions.onSelectPreviousVoiceScriptSegment()
        #expect(router.selectedSubtitleDirection == -1)
        #expect(router.selectedVoiceScriptDirection == nil)

        actions.onSelectNextVoiceScriptSegment()
        #expect(router.selectedSubtitleDirection == 1)
    }

    @Test func forwardsBoundaryDragAndMergeProposalActions() {
        let router = EditorCanvasActionRouterProbe()
        let actions = EditorCanvasActions.make(router: router)
        let segmentID = UUID()
        let proposal = SubtitleSegmentMergeProposal(
            leftSegmentID: segmentID,
            rightSegmentID: UUID(),
            keepSegmentID: segmentID,
            coveredSegmentIDs: [UUID()],
            draggedSegmentID: segmentID,
            target: .next,
            proposedStartFrame: 10,
            proposedEndFrame: 30
        )

        actions.onBeginSubtitleBoundaryDrag(segmentID, .start, .singleEdge)
        actions.onFinishSubtitleBoundaryDrag(segmentID, .end, .pairedBoundary, 42)
        actions.onCancelSubtitleBoundaryDrag()
        actions.onMergeSubtitleSegments(proposal, .singleLine)
        actions.onOverwriteSubtitleMergeProposal(proposal)
        actions.onDeleteSubtitleMergeProposal(proposal)

        #expect(router.beganBoundaryDrag?.0 == segmentID)
        #expect(router.beganBoundaryDrag?.1 == .start)
        #expect(router.beganBoundaryDrag?.2 == .singleEdge)
        #expect(router.finishedBoundaryDrag?.0 == segmentID)
        #expect(router.finishedBoundaryDrag?.1 == .end)
        #expect(router.finishedBoundaryDrag?.2 == .pairedBoundary)
        #expect(router.finishedBoundaryDrag?.3 == 42)
        #expect(router.didCancelBoundaryDrag)
        #expect(router.mergedProposal?.draggedSegmentID == proposal.draggedSegmentID)
        #expect(router.overwrittenProposal?.draggedSegmentID == proposal.draggedSegmentID)
        #expect(router.deletedProposal?.draggedSegmentID == proposal.draggedSegmentID)
    }

    @Test func forwardsSelectionMoveAndSegmentMoveActions() {
        let router = EditorCanvasActionRouterProbe()
        let actions = EditorCanvasActions.make(router: router)
        let selection = SubtitleSegmentSelectionActionState(
            anchorSegmentID: UUID(),
            selectedSegmentIDs: [UUID(), UUID()],
            targetSegmentID: UUID(),
            direction: .next,
            startFrame: 11,
            endFrame: 22
        )
        let segmentID = UUID()

        actions.onMergeSubtitleSelection(selection, .singleLine)
        actions.onOverwriteSubtitleSelection(selection)
        actions.onRequestSubtitleSelectionActionFromDrag(selection)
        actions.onBeginSubtitleSelectionMove(selection)
        actions.onFinishSubtitleSelectionMove(selection, 88)
        actions.onDeleteSubtitleSelection(selection)
        actions.onBeginSubtitleSegmentMove(segmentID)
        let committedStartFrame = actions.onFinishSubtitleSegmentMove(
            segmentID,
            99
        )
        actions.onCancelSubtitleSegmentMove(segmentID)

        #expect(router.mergedSelection?.anchorSegmentID == selection.anchorSegmentID)
        #expect(router.overwrittenSelection?.anchorSegmentID == selection.anchorSegmentID)
        #expect(router.requestedSelectionFromDrag?.anchorSegmentID == selection.anchorSegmentID)
        #expect(router.beganSelectionMove?.anchorSegmentID == selection.anchorSegmentID)
        #expect(router.finishedSelectionMove?.0.anchorSegmentID == selection.anchorSegmentID)
        #expect(router.finishedSelectionMove?.1 == 88)
        #expect(router.deletedSelection?.anchorSegmentID == selection.anchorSegmentID)
        #expect(router.beganSegmentMoveID == segmentID)
        #expect(router.finishedSegmentMove?.0 == segmentID)
        #expect(router.finishedSegmentMove?.1 == 99)
        #expect(committedStartFrame == 99)
        #expect(router.cancelledSegmentMoveID == segmentID)
    }
}
