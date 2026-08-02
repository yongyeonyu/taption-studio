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
            isHardwareKeyboardActive: isHardwareKeyboardActiveForInputRouting
        )
    }

    var layoutKeyboardHeight: CGFloat {
        EditorKeyboardLayoutPolicy.effectiveSoftwareKeyboardHeight(
            measuredHeight: keyboardHeight,
            isHardwareKeyboardActive: isHardwareKeyboardActiveForInputRouting
        )
    }

    /// Owner 667 single source: everything that claims "the keyboard is up"
    /// — the editing UI mode, the edit-mode frames, and the
    /// `is_keyboard_visible_during_editing` flag — reads this one value.
    var isLayoutSoftwareKeyboardPresented: Bool {
        EditorKeyboardLayoutPolicy.isSoftwareKeyboardPresented(
            measuredHeight: keyboardHeight,
            isHardwareKeyboardActive: isHardwareKeyboardActiveForInputRouting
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
        // Owner 667: this early return used to be the ONLY way back out of the
        // keyboard-editing layout, and it was gated on `routesTextNavigation` /
        // `hasActiveTextInputRegistration` / retention — i.e. on the very
        // editing state that keeps the layout alive, so a hidden keyboard with a
        // live editing session never recovered. `EditorUIMode.resolve` now
        // requires a presented keyboard on its own, outside every editing-session
        // gate; this refinement is kept only for the cases it already covered.
        if shouldUseLandscapeNormalAfterKeyboardDismissal(baseMode: baseMode) {
            return .landscapeNormal
        }
        return EditorUIMode.resolve(
            baseMode: baseMode,
            editorMode: editorMode,
            keyboardFocus: keyboardFocus,
            routesTextNavigation: textInputNavigationController.shouldRouteSpecialNavigationToTextEditing,
            isSoftwareKeyboardPresented: isLayoutSoftwareKeyboardPresented,
            isHardwareKeyboardActive: isHardwareKeyboardActiveForInputRouting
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
        // Owner (07-18): the edit-exit hold keeps the soft keyboard up AFTER
        // a deliberate exit — that residual state is playback, not editing,
        // so it must not light up editing chrome / keyboard-navigation
        // overlays / the editing playback route. Session-driven retention
        // (transfers, << >> navigation) still counts.
        let retentionCountsAsEditing =
            textInputNavigationController.isKeyboardRetentionActive
            && !(textInputNavigationController.isEditExitKeyboardRetentionHoldActive
                && editorMode.activeEditingSession == nil)
        let hasLiveTextInputRoute =
            isSubtitleEditorTextFocused
            || isTimelineSubtitleTextFocused
            || textInputNavigationController.hasFocusedTextInputRegistration
            || textInputNavigationController.hasAnyActiveTextInputRegistration
            || retentionCountsAsEditing
            || textInputNavigationController.shouldRouteSpecialNavigationToTextEditing
        guard editorMode.isEditing || editorUIMode?.isEditing == true else {
            return hasLiveTextInputRoute
        }
        return hasLiveTextInputRoute || layoutKeyboardHeight > 80
    }
}
