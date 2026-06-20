import Foundation
import Testing
@testable import Taption

struct EditorModeTests {
    @Test func editingTimelineTracksTargetSelectionAndFocusState() {
        let segmentID = UUID()
        let selectedID = UUID()

        let mode = EditorMode.editingTimeline(
            segmentID: segmentID,
            selectedID: selectedID,
            focusState: .focused,
            isKeyboardNavigationActive: true
        )

        #expect(mode.isEditing)
        #expect(mode.selectedSubtitleID == selectedID)
        #expect(mode.editingTimelineSubtitleID == segmentID)
        #expect(mode.editingSubtitleEditorID == nil)
        #expect(mode.isTimelineSubtitleTextFocused)
        #expect(!mode.isSubtitleEditorTextFocused)
        #expect(mode.activeEditingSession?.isKeyboardNavigationActive == true)
    }

    @Test func editingSubtitleEditorTracksIndependentSurface() {
        let segmentID = UUID()

        let mode = EditorMode.editingSubtitleEditor(
            segmentID: segmentID,
            focusState: .pendingAcquisition
        )

        #expect(mode.isEditing)
        #expect(mode.selectedSubtitleID == segmentID)
        #expect(mode.editingSubtitleEditorID == segmentID)
        #expect(mode.editingTimelineSubtitleID == nil)
        #expect(!mode.isSubtitleEditorTextFocused)
        #expect(!mode.isTimelineSubtitleTextFocused)
    }

    @Test func updatingEditingTargetKeepsSessionCoherent() {
        let originalID = UUID()
        let nextID = UUID()

        let mode = EditorMode.editingTimeline(segmentID: originalID)
            .updatingEditingTarget(nextID, focusState: .transferring)

        #expect(mode.selectedSubtitleID == nextID)
        #expect(mode.editingTimelineSubtitleID == nextID)
        #expect(mode.activeEditingSession?.focusState == .transferring)
    }

    @Test func updatingEditingTargetKeepsGapRetentionSessionCoherent() {
        let subtitleID = UUID()
        let gapID = UUID()

        let mode = EditorMode.editingTimeline(segmentID: subtitleID, focusState: .focused)
            .updatingEditingTarget(gapID, focusState: .keyboardRetained)

        #expect(mode.selectedSubtitleID == gapID)
        #expect(mode.editingTimelineSubtitleID == gapID)
        #expect(mode.activeEditingSession?.focusState == .keyboardRetained)
        #expect(!mode.isTimelineSubtitleTextFocused)
    }

    @Test func timelineNavigationTextTransferPolicySuppressesDuringActiveScrub() {
        #expect(
            TimelineNavigationTextTransferPolicy.shouldSuppressTextTransfer(
                isTimelineNavigationSelectionSource: true,
                isTimedSuppressionActive: false,
                isScrubActive: true
            )
        )
        #expect(
            TimelineNavigationTextTransferPolicy.shouldSuppressTextTransfer(
                isTimelineNavigationSelectionSource: true,
                isTimedSuppressionActive: true,
                isScrubActive: false
            )
        )
        #expect(
            !TimelineNavigationTextTransferPolicy.shouldSuppressTextTransfer(
                isTimelineNavigationSelectionSource: false,
                isTimedSuppressionActive: true,
                isScrubActive: true
            )
        )
        #expect(
            !TimelineNavigationTextTransferPolicy.shouldSuppressTextTransfer(
                isTimelineNavigationSelectionSource: true,
                isTimedSuppressionActive: false,
                isScrubActive: false
            )
        )
    }

    @Test func timelineNavigationTextTransferPolicyAllowsTimelineEditingPlaybackTransferForSubtitles() {
        #expect(
            !TimelineNavigationTextTransferPolicy.shouldSuppressTextTransfer(
                isTimelineNavigationSelectionSource: false,
                isTimedSuppressionActive: false,
                isScrubActive: false,
                isPlaybackSelectionSource: true,
                allowsPlaybackSelectionTransfer: true
            )
        )
    }

    @Test func timelineNavigationTextTransferPolicySuppressesPlaybackTransferWithoutInlineTimelineEditing() {
        #expect(
            TimelineNavigationTextTransferPolicy.shouldSuppressTextTransfer(
                isTimelineNavigationSelectionSource: false,
                isTimedSuppressionActive: false,
                isScrubActive: false,
                isPlaybackSelectionSource: true,
                allowsPlaybackSelectionTransfer: false
            )
        )
    }
}
