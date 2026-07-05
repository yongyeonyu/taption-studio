import SwiftUI

extension EditorCanvasView {
    func editorUIMode(
        for size: CGSize,
        topReservedHeight: CGFloat,
        keyboardFocus: EditorKeyboardFocusContext
    ) -> EditorUIMode? {
        let canvas = EditorWidgetLayoutBuilder.availableSize(
            for: size,
            topReservedHeight: topReservedHeight
        )
        let baseMode = EditorWidgetLayoutBuilder.mode(
            for: canvas,
            keyboardFocus: .none
        )
        if shouldUseLandscapeNormalAfterKeyboardDismissal(baseMode: baseMode) {
            return .landscapeNormal
        }
        return EditorUIMode.resolve(
            baseMode: baseMode,
            editorMode: editorMode,
            keyboardFocus: keyboardFocus,
            routesTextNavigation: textInputNavigationController.shouldRouteSpecialNavigationToTextEditing
        )
    }

    private func shouldUseLandscapeNormalAfterKeyboardDismissal(
        baseMode: EditorWidgetLayoutMode
    ) -> Bool {
        KeyboardNavigationOverlayPolicy.shouldUseLandscapeNormalAfterKeyboardDismissal(
            baseMode: baseMode,
            hasEditingSession: editorMode.isEditing,
            routesTextNavigation: textInputNavigationController.shouldRouteSpecialNavigationToTextEditing,
            hasActiveTextInputRegistration: textInputNavigationController.hasAnyActiveTextInputRegistration,
            hasPendingExplicitKeyboardHide: textInputNavigationController.hasPendingExplicitKeyboardHide,
            isKeyboardRetentionActive: textInputNavigationController.isKeyboardRetentionActive,
            isSubtitleEditorTextFocused: isSubtitleEditorTextFocused,
            isTimelineSubtitleTextFocused: isTimelineSubtitleTextFocused,
            keyboardHeight: keyboardHeight
        )
    }

    func isEditingOrRetainingKeyboard(editorUIMode: EditorUIMode?) -> Bool {
        let hasLiveTextInputRoute =
            isSubtitleEditorTextFocused
            || isTimelineSubtitleTextFocused
            || textInputNavigationController.hasFocusedTextInputRegistration
            || textInputNavigationController.hasAnyActiveTextInputRegistration
            || textInputNavigationController.isKeyboardRetentionActive
            || textInputNavigationController.shouldRouteSpecialNavigationToTextEditing
        guard editorMode.isEditing || editorUIMode?.isEditing == true else {
            return hasLiveTextInputRoute
        }
        return hasLiveTextInputRoute || keyboardHeight > 80
    }
}
