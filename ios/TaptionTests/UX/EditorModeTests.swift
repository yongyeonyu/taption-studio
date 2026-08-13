import Foundation
import Testing
@testable import Taption

struct EditorModeTests {
    @MainActor
    @Test func editFrameIsPrewarmedInNormalModeAndRefinedByLiveKeyboard() throws {
        let store = TimelineInteractionStateStore()
        let normal = try #require(
            store.prepareNormalFrameLayout(
                containerSize: CGSize(width: 1_194, height: 834),
                topReservedHeight: 0,
                layoutPreference: nil,
                sourceAspectRatio: 16.0 / 9.0
            )
        )
        let retainedNormal = try #require(
            store.prepareNormalFrameLayout(
                containerSize: CGSize(width: 1_194, height: 834),
                topReservedHeight: 0,
                layoutPreference: nil,
                sourceAspectRatio: 16.0 / 9.0
            )
        )
        #expect(retainedNormal == normal)
        #expect(store.normalFrameLayoutBuildCountForTesting == 1)

        let prewarmed = try #require(
            store.prepareLandscapeEditingFrameLayout(
                containerSize: CGSize(width: 1_194, height: 834),
                topReservedHeight: 0,
                liveKeyboardHeight: 0,
                videoStartX: nil,
                timelineStackBottomY: nil,
                sourceAspectRatio: 16.0 / 9.0,
                timelineStackHeights: nil,
                controlColumnOnLeading: false
            )
        )
        #expect(store.cachedLandscapeEditingFrameLayoutForTesting == prewarmed)
        let retainedPrewarm = try #require(
            store.prepareLandscapeEditingFrameLayout(
                containerSize: CGSize(width: 1_194, height: 834),
                topReservedHeight: 0,
                liveKeyboardHeight: 0,
                videoStartX: nil,
                timelineStackBottomY: nil,
                sourceAspectRatio: 16.0 / 9.0,
                timelineStackHeights: nil,
                controlColumnOnLeading: false
            )
        )
        #expect(retainedPrewarm == prewarmed)
        #expect(store.landscapeEditingFrameLayoutBuildCountForTesting == 1)

        let measured = try #require(
            store.prepareLandscapeEditingFrameLayout(
                containerSize: CGSize(width: 1_194, height: 834),
                topReservedHeight: 0,
                liveKeyboardHeight: 350,
                videoStartX: nil,
                timelineStackBottomY: nil,
                sourceAspectRatio: 16.0 / 9.0,
                timelineStackHeights: nil,
                controlColumnOnLeading: false
            )
        )
        #expect(measured.keyboardTopY == 484)
        #expect(store.cachedLandscapeEditingFrameLayoutForTesting == measured)
        #expect(store.landscapeEditingFrameLayoutBuildCountForTesting == 2)
    }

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

    @MainActor
    @Test func transitionStoreAdmitsPencilAndF2OnlyFromNormalMode() {
        let pencilTarget = UUID()
        let f2Target = UUID()
        let store = EditorModeTransitionStore()

        #expect(
            store.enterEditing(
                .editingSubtitleEditor(segmentID: pencilTarget),
                trigger: .pencil
            )
        )
        #expect(store.mode.editingSubtitleEditorID == pencilTarget)
        #expect(
            !store.enterEditing(
                .editingTimeline(segmentID: f2Target),
                trigger: .pencil
            )
        )
        #expect(
            !store.enterEditing(
                .editingTimeline(segmentID: f2Target),
                trigger: .f2
            )
        )
        #expect(store.mode.editingSubtitleEditorID == pencilTarget)

        let f2Store = EditorModeTransitionStore()
        #expect(
            f2Store.enterEditing(
                .editingTimeline(segmentID: f2Target),
                trigger: .f2
            )
        )
        #expect(f2Store.mode.editingTimelineSubtitleID == f2Target)
    }

    @MainActor
    @Test func transitionStoreLetsExplicitEntryRetargetWithinTheSession() {
        let firstID = UUID()
        let secondID = UUID()
        let store = EditorModeTransitionStore()

        #expect(
            store.enterEditing(
                .editingSubtitleEditor(segmentID: firstID),
                trigger: .pencil
            )
        )
        #expect(
            store.retargetEditing(
                .editingSubtitleEditor(segmentID: secondID),
                trigger: .sessionContinuation
            )
        )
        #expect(store.mode.editingSubtitleEditorID == secondID)
    }

    @MainActor
    @Test func transitionStoreHasOnlyTwoTerminalExitReasons() {
        for reason in [
            SubtitleEditingTerminalExitTrigger.pencilToggle,
            .softwareKeyboardHide
        ] {
            let segmentID = UUID()
            let store = EditorModeTransitionStore(
                initialMode: .editingTimeline(segmentID: segmentID)
            )

            #expect(store.exitEditing(reason: reason, selectedID: segmentID))
            #expect(!store.mode.isEditing)
            #expect(store.mode.selectedSubtitleID == segmentID)
        }
    }

    @MainActor
    @Test func nonTerminalUpdatesCannotCrossTheModeBoundary() {
        let segmentID = UUID()
        let normalStore = EditorModeTransitionStore()
        #expect(
            !normalStore.updateEditingSession(
                .editingTimeline(segmentID: segmentID)
            )
        )
        #expect(!normalStore.mode.isEditing)

        let editingStore = EditorModeTransitionStore(
            initialMode: .editingTimeline(segmentID: segmentID)
        )
        #expect(!editingStore.updateNormalSelection(nil))
        #expect(editingStore.mode.isEditing)
    }
}
