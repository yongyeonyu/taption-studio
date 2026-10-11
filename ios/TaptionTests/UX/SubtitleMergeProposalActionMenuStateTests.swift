import CoreGraphics
import Foundation
import Testing
@testable import Taption

@Suite("Subtitle merge proposal action menu state")
struct SubtitleMergeProposalActionMenuStateTests {
    @Test func keyboardSilenceProposalEnablesMergeWithoutDestructiveTextActions() throws {
        let caption = SubtitleSegment(index: 1, start: 0, end: 1, text: "Keep")
        let silence = SubtitleTimelineRows.silenceSegment(startFrame: 30, endFrame: 60, fps: 30, index: 2)
        let proposal = try #require(SubtitleSegmentMergeProposal.resolveForKeyboardMerge(
            from: [caption, silence], segmentID: silence.id, target: .previous, fps: 30, totalFrames: 60
        ))
        let state = SubtitleMergeProposalActionMenuState.resolve(from: proposal)
        #expect(state.mergeEnabled)
        #expect(!state.overwriteEnabled)
        #expect(!state.deleteEnabled)
        #expect(state.isEnabled(.mergeSingle))
        #expect(state.isEnabled(.mergeMulti))
    }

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

    @Test func keyboardSelectionStartsAtMergeAndMovesAcrossEnabledGrid() {
        let proposal = SubtitleSegmentMergeProposal(
            leftSegmentID: UUID(),
            rightSegmentID: UUID(),
            keepSegmentID: UUID(),
            coveredSegmentIDs: [UUID()],
            draggedSegmentID: UUID(),
            target: .next,
            proposedStartFrame: 10,
            proposedEndFrame: 40
        )
        let state = SubtitleMergeProposalActionMenuState.resolve(from: proposal)

        #expect(
            SubtitleMergeProposalKeyboardSelection.mergeSingle.moved(
                horizontal: 1,
                vertical: 0,
                menuState: state
            ) == .overwrite
        )
        #expect(
            SubtitleMergeProposalKeyboardSelection.overwrite.moved(
                horizontal: 0,
                vertical: 1,
                menuState: state
            ) == .delete
        )
    }

    @Test func keyboardSelectionDoesNotEnterDisabledOverwriteSlot() {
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

        #expect(
            SubtitleMergeProposalKeyboardSelection.mergeSingle.moved(
                horizontal: 1,
                vertical: 0,
                menuState: state
            ) == .mergeSingle
        )
    }

    @Test func longPressProposalKeepsExplicitActionMenu() {
        let proposal = SubtitleSegmentMergeProposal(
            leftSegmentID: UUID(),
            rightSegmentID: UUID(),
            keepSegmentID: UUID(),
            coveredSegmentIDs: [UUID()],
            draggedSegmentID: UUID(),
            target: .next,
            proposedStartFrame: 20,
            proposedEndFrame: 80,
            presentation: .segmentLongPress
        )

        let state = SubtitleMergeProposalActionMenuState.resolve(from: proposal)
        #expect(state.mergeEnabled)
        #expect(state.overwriteEnabled)
        #expect(state.deleteEnabled)
    }

    @Test func overwriteSweepOffersOverwriteWithoutMergeOrDelete() {
        let proposal = SubtitleSegmentMergeProposal(
            leftSegmentID: UUID(),
            rightSegmentID: UUID(),
            keepSegmentID: UUID(),
            coveredSegmentIDs: [UUID()],
            draggedSegmentID: UUID(),
            target: .next,
            proposedStartFrame: 20,
            proposedEndFrame: 80,
            presentation: .overwriteSweep
        )

        let state = SubtitleMergeProposalActionMenuState.resolve(from: proposal)
        #expect(!state.mergeEnabled)
        #expect(state.overwriteEnabled)
        #expect(!state.deleteEnabled)
    }

    @Test func selectionMenuKeepsDeleteEnabledForAnchorOnlySelection() {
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
        #expect(state.deleteEnabled)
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

    @Test func nleClipMenuKeepsOnlyDeleteWhenMergeIsUnavailable() {
        let proposal = NLEMulticlipTimelinePlanner.ClipMergeProposal(
            clipID: "clip_a",
            coveredClipID: "clip_b",
            keepClipID: "clip_a",
            leftClipID: "clip_a",
            rightClipID: "clip_b",
            target: .next,
            edge: .trailing,
            proposedStartFrame: 0,
            proposedEndFrame: 150,
            allowsMerge: false,
            allowsOverwrite: true
        )

        let state = NLEClipMergeProposalActionMenuState.resolve(from: proposal)

        #expect(state == NLEClipMergeProposalActionMenuState(
            mergeEnabled: false,
            deleteEnabled: true
        ))
    }

    @Test func nleClipMenuEnablesMergeAndDeleteWhenSplitPiecesCanHeal() {
        let proposal = NLEMulticlipTimelinePlanner.ClipMergeProposal(
            clipID: "clip_b",
            coveredClipID: "clip_b_cut_120",
            keepClipID: "clip_b",
            leftClipID: "clip_b",
            rightClipID: "clip_b_cut_120",
            target: .next,
            edge: .trailing,
            proposedStartFrame: 90,
            proposedEndFrame: 150,
            allowsMerge: true,
            allowsOverwrite: false
        )

        let state = NLEClipMergeProposalActionMenuState.resolve(from: proposal)

        #expect(state == NLEClipMergeProposalActionMenuState(
            mergeEnabled: true,
            deleteEnabled: true
        ))
    }

    @Test func popupPlacementKeepsContentAboveKeyboard() {
        let policy = TouchWidgetPopupPlacementPolicy(
            containerSize: CGSize(width: 1366, height: 1024),
            keyboardHeight: 430
        )

        let contentSize = policy.contentMaxSize
        let contentFrame = CGRect(
            x: (policy.availableRect.width - contentSize.width) / 2,
            y: (policy.availableRect.height - contentSize.height) / 2,
            width: contentSize.width,
            height: contentSize.height
        )

        #expect(policy.isClampedByKeyboard)
        #expect(policy.availableRect.maxY < 1024 - 430)
        #expect(policy.separatedFromKeyboard(contentFrame: contentFrame))
    }

    @Test func popupPlacementShrinksHeightWhenKeyboardConsumesSpace() {
        let policy = TouchWidgetPopupPlacementPolicy(
            containerSize: CGSize(width: 820, height: 520),
            keyboardHeight: 360
        )

        #expect(policy.contentMaxSize.height <= policy.availableRect.height)
        #expect(policy.contentMaxSize.width <= TouchWidgetPopupPlacementPolicy.maximumContentWidth)
    }

    @Test func splitPopupPlacementCanUseEightyPercentOfAvailableWidth() {
        let policy = TouchWidgetPopupPlacementPolicy(
            containerSize: CGSize(width: 1366, height: 1024),
            keyboardHeight: 0
        )

        let defaultSize = policy.contentMaxSize
        let splitSize = policy.contentMaxSize(for: "split")

        #expect(defaultSize.width == TouchWidgetPopupPlacementPolicy.maximumContentWidth)
        #expect(abs(splitSize.width - (CGFloat(1366) * TouchWidgetPopupPlacementPolicy.splitContentWidthRatio)) < 0.001)
    }

    @Test func popupPlacementDoesNotDoubleSubtractKeyboardReducedContainer() {
        let policy = TouchWidgetPopupPlacementPolicy(
            containerSize: CGSize(width: 1366, height: 494),
            keyboardHeight: 498
        )

        #expect(policy.treatsContainerAsAlreadyKeyboardReduced)
        #expect(policy.sanitizedKeyboardHeight == 0)
        #expect(policy.availableRect.height > 400)
        #expect(policy.contentMaxSize.height > 300)
    }
}
