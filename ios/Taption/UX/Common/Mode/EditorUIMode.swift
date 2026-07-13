import CoreGraphics
import Foundation

nonisolated enum EditorKeyboardLayoutPolicy {
    static func effectiveSoftwareKeyboardHeight(
        measuredHeight: CGFloat,
        isHardwareKeyboardActive: Bool
    ) -> CGFloat {
        isHardwareKeyboardActive ? 0 : max(0, measuredHeight)
    }
}

nonisolated enum EditorTextEntryMode: String, Equatable, Sendable {
    case normal
    case softwareKeyboardEditing = "software_keyboard_editing"
    case hardwareKeyboardEditing = "hardware_keyboard_editing"

    static func resolve(
        isEditingOrRetaining: Bool,
        isHardwareKeyboardActive: Bool
    ) -> Self {
        guard isEditingOrRetaining else { return .normal }
        return isHardwareKeyboardActive ? .hardwareKeyboardEditing : .softwareKeyboardEditing
    }

    var allowsTouchWidgetDoubleTapEditingEntry: Bool {
        self != .hardwareKeyboardEditing
    }

    var usesSoftwareKeyboardLayout: Bool {
        self == .softwareKeyboardEditing
    }
}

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
        routesTextNavigation: Bool,
        isHardwareKeyboardActive: Bool = false
    ) -> EditorUIMode? {
        resolve(
            baseMode: baseMode,
            isEditingOrRetaining: editorMode.isEditing
                || keyboardFocus != .none
                || routesTextNavigation,
            isHardwareKeyboardActive: isHardwareKeyboardActive
        )
    }

    static func resolve(
        baseMode: EditorWidgetLayoutMode,
        isEditingOrRetaining: Bool,
        isHardwareKeyboardActive: Bool = false
    ) -> EditorUIMode? {
        switch baseMode {
        case .padLandscape:
            if isHardwareKeyboardActive { return .landscapeNormal }
            return isEditingOrRetaining ? .landscapeEditing : .landscapeNormal
        case .padPortraitIntegrated:
            if isHardwareKeyboardActive { return .portraitNormal }
            return isEditingOrRetaining ? .portraitEditing : .portraitNormal
        case .phonePortrait, .keyboardFocused:
            return nil
        }
    }
}
