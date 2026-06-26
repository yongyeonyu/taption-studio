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

    @Test func playbackVisualSelectionDoesNotRetargetLiveTextInputOwner() {
        let editingID = UUID()
        let playbackSelectedID = UUID()

        let mode = EditorMode.editingTimeline(
            segmentID: editingID,
            focusState: .focused,
            isKeyboardNavigationActive: false
        )
        .updatingPlaybackVisualSelection(
            playbackSelectedID,
            isKeyboardNavigationActive: true
        )

        #expect(mode.selectedSubtitleID == playbackSelectedID)
        #expect(mode.editingTimelineSubtitleID == editingID)
        #expect(!mode.isTimelineSubtitleTextFocused)
        #expect(mode.activeEditingSession?.focusState == .keyboardRetained)
        #expect(mode.activeEditingSession?.isKeyboardNavigationActive == true)
    }
}
