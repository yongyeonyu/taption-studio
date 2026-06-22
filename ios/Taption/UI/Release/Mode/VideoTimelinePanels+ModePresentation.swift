import CoreGraphics

nonisolated enum VideoTimelineModePresentationPolicy {
    static func usesLandscapeEditingControlColumn(
        editorUIMode: EditorUIMode?,
        isTimelineTextEditingOrPreservingKeyboard: Bool,
        keepsTouchWidgetVisibleDuringEditing: Bool,
        isSoftwareKeyboardVisibleDuringEditing: Bool
    ) -> Bool {
        if let editorUIMode {
            return editorUIMode == .landscapeEditing
        }
        return isTimelineTextEditingOrPreservingKeyboard
            && !keepsTouchWidgetVisibleDuringEditing
            && isSoftwareKeyboardVisibleDuringEditing
    }

    static func forcesRightControlColumn(
        editorUIMode: EditorUIMode?,
        fallback: Bool
    ) -> Bool {
        editorUIMode.map { $0 == .landscapeEditing } ?? fallback
    }

    static func layoutLogValue(
        editorUIMode: EditorUIMode?,
        fallback: String
    ) -> String {
        guard let editorUIMode else {
            return fallback
        }
        switch editorUIMode {
        case .portraitEditing:
            return "portrait_integrated"
        case .landscapeEditing:
            return "landscape_keyboard_editing"
        case .landscapeNormal, .portraitNormal:
            return "normal"
        }
    }

    static func uiModeLogValue(_ editorUIMode: EditorUIMode?) -> String {
        editorUIMode?.logValue ?? "fallback"
    }
}
