import Foundation

nonisolated enum EditorUIMode: Equatable, Sendable {
    case landscapeNormal
    case landscapeEditing
    case portraitNormal
    case portraitEditing

    var isLandscape: Bool {
        switch self {
        case .landscapeNormal, .landscapeEditing:
            return true
        case .portraitNormal, .portraitEditing:
            return false
        }
    }

    var isPortrait: Bool {
        !isLandscape
    }

    var isEditing: Bool {
        switch self {
        case .landscapeEditing, .portraitEditing:
            return true
        case .landscapeNormal, .portraitNormal:
            return false
        }
    }

    var isNormal: Bool {
        !isEditing
    }

    var logValue: String {
        switch self {
        case .landscapeNormal:
            return "landscape_normal"
        case .landscapeEditing:
            return "landscape_editing"
        case .portraitNormal:
            return "portrait_normal"
        case .portraitEditing:
            return "portrait_editing"
        }
    }

    static func resolve(
        baseMode: EditorWidgetLayoutMode,
        editorMode: EditorMode,
        keyboardFocus: EditorKeyboardFocusContext,
        routesTextNavigation: Bool
    ) -> EditorUIMode? {
        resolve(
            baseMode: baseMode,
            isEditingOrRetaining: editorMode.isEditing
                || keyboardFocus != .none
                || routesTextNavigation
        )
    }

    static func resolve(
        baseMode: EditorWidgetLayoutMode,
        isEditingOrRetaining: Bool
    ) -> EditorUIMode? {
        switch baseMode {
        case .padLandscape:
            return isEditingOrRetaining ? .landscapeEditing : .landscapeNormal
        case .padPortraitIntegrated:
            return isEditingOrRetaining ? .portraitEditing : .portraitNormal
        case .phonePortrait, .keyboardFocused:
            return nil
        }
    }
}
