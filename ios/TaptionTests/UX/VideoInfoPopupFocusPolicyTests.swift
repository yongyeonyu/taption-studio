import Foundation
import Testing
@testable import Taption

struct VideoInfoPopupFocusPolicyTests {
    @Test func openingVideoInfoPreservesSubtitleEditorTextEditingMode() {
        let segmentID = UUID()
        let mode = EditorMode.editingSubtitleEditor(
            segmentID: segmentID,
            focusState: .focused,
            isKeyboardNavigationActive: true
        )

        let resolved = VideoInfoPopupFocusPolicy.modeAfterOpeningVideoInfo(currentMode: mode)

        #expect(resolved == mode)
        #expect(resolved.isEditing)
        #expect(resolved.editingSubtitleEditorID == segmentID)
        #expect(resolved.activeEditingSession?.focusState == .focused)
        #expect(resolved.activeEditingSession?.isKeyboardNavigationActive == true)
    }

    @Test func openingVideoInfoPreservesTimelineTextEditingMode() {
        let segmentID = UUID()
        let mode = EditorMode.editingTimeline(
            segmentID: segmentID,
            focusState: .keyboardRetained,
            isKeyboardNavigationActive: true
        )

        let resolved = VideoInfoPopupFocusPolicy.modeAfterOpeningVideoInfo(currentMode: mode)

        #expect(resolved == mode)
        #expect(resolved.isEditing)
        #expect(resolved.editingTimelineSubtitleID == segmentID)
        #expect(resolved.activeEditingSession?.focusState == .keyboardRetained)
        #expect(resolved.activeEditingSession?.isKeyboardNavigationActive == true)
    }
}
