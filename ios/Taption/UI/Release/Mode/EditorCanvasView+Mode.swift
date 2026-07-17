import SwiftUI

extension EditorCanvasView {
    var editorTextEntryMode: EditorTextEntryMode {
        EditorTextEntryMode.resolve(
            isEditingOrRetaining: editorMode.isEditing
                || isSubtitleEditorTextFocused
                || isTimelineSubtitleTextFocused
                || textInputNavigationController.hasAnyActiveTextInputRegistration
                || textInputNavigationController.isKeyboardRetentionActive
                || textInputNavigationController.shouldRouteSpecialNavigationToTextEditing,
            isHardwareKeyboardActive: isHardwareKeyboardConnected
        )
    }

    var layoutKeyboardHeight: CGFloat {
        EditorKeyboardLayoutPolicy.effectiveSoftwareKeyboardHeight(
            measuredHeight: keyboardHeight,
            isHardwareKeyboardActive: isHardwareKeyboardConnected
        )
    }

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
            routesTextNavigation: textInputNavigationController.shouldRouteSpecialNavigationToTextEditing,
            isHardwareKeyboardActive: isHardwareKeyboardConnected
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
            keyboardHeight: layoutKeyboardHeight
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
        return hasLiveTextInputRoute || layoutKeyboardHeight > 80
    }
}
