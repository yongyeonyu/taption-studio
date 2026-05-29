import Foundation
import Testing
@testable import iPadSubtitleEditor

@Suite("Subtitle merge proposal action menu state")
struct SubtitleMergeProposalActionMenuStateTests {
    @Test func mergeOnlyProposalKeepsThreeSlotsButDisablesOverwriteAndDelete() {
        let proposal = SubtitleSegmentMergeProposal(
            leftSegmentID: UUID(),
            rightSegmentID: UUID(),
            keepSegmentID: UUID(),
            coveredSegmentIDs: [UUID()],
            draggedSegmentID: UUID(),
            isMergeOnly: true,
            target: .next,
            proposedStartFrame: 10,
            proposedEndFrame: 40
        )

        let state = SubtitleMergeProposalActionMenuState.resolve(from: proposal)

        #expect(state.mergeEnabled)
        #expect(!state.overwriteEnabled)
        #expect(!state.deleteEnabled)
    }

    @Test func standardProposalEnablesAllActions() {
        let proposal = SubtitleSegmentMergeProposal(
            leftSegmentID: UUID(),
            rightSegmentID: UUID(),
            keepSegmentID: UUID(),
            coveredSegmentIDs: [UUID()],
            draggedSegmentID: UUID(),
            isMergeOnly: false,
            target: .previous,
            proposedStartFrame: 20,
            proposedEndFrame: 80
        )

        let state = SubtitleMergeProposalActionMenuState.resolve(from: proposal)

        #expect(state.mergeEnabled)
        #expect(state.overwriteEnabled)
        #expect(state.deleteEnabled)
    }

    @Test func selectionMenuDisablesMergeAndOverwriteForAnchorOnlySelection() {
        let anchorID = UUID()
        let selection = SubtitleSegmentSelectionActionState(
            anchorSegmentID: anchorID,
            selectedSegmentIDs: [anchorID],
            targetSegmentID: nil,
            direction: nil,
            startFrame: 30,
            endFrame: 60
        )

        let state = SubtitleSelectionActionMenuState.resolve(from: selection)

        #expect(!state.mergeEnabled)
        #expect(!state.overwriteEnabled)
        #expect(!state.deleteEnabled)
    }

    @Test func selectionMenuEnablesAllActionsForMultiSelection() {
        let anchorID = UUID()
        let secondID = UUID()
        let selection = SubtitleSegmentSelectionActionState(
            anchorSegmentID: anchorID,
            selectedSegmentIDs: [anchorID, secondID],
            targetSegmentID: secondID,
            direction: .next,
            startFrame: 30,
            endFrame: 90
        )

        let state = SubtitleSelectionActionMenuState.resolve(from: selection)

        #expect(state.mergeEnabled)
        #expect(state.overwriteEnabled)
        #expect(state.deleteEnabled)
    }
}
