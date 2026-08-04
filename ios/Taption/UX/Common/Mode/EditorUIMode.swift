import CoreGraphics
import Foundation

nonisolated enum EditorKeyboardLayoutPolicy {
    /// The ONE height above which a software keyboard counts as presented.
    ///
    /// Owner 667 defect: `layout_mode == landscape_keyboard_editing` was logged
    /// together with `is_keyboard_visible_during_editing == false` — the
    /// keyboard had gone but the compressed edit-mode layout stayed. That was
    /// possible because the editing UI mode was resolved from the editing
    /// session alone while every geometry consumer (`EditorFrameLayout
    /// .landscapeEditing`, `EditorWidgetLayoutBuilder.keyboardEditingFrames`,
    /// `shouldUsePortraitIntegratedTouchWidget`) independently re-tested its own
    /// `> 80` copy. They now all read this single threshold.
    static let presentedSoftwareKeyboardMinimumHeight: CGFloat = 80

    static func effectiveSoftwareKeyboardHeight(
        measuredHeight: CGFloat,
        isHardwareKeyboardActive: Bool
    ) -> CGFloat {
        isHardwareKeyboardActive ? 0 : max(0, measuredHeight)
    }

    /// Single source of truth for "a software keyboard is on screen right now".
    static func isSoftwareKeyboardPresented(
        measuredHeight: CGFloat,
        isHardwareKeyboardActive: Bool
    ) -> Bool {
        effectiveSoftwareKeyboardHeight(
            measuredHeight: measuredHeight,
            isHardwareKeyboardActive: isHardwareKeyboardActive
        ) > presentedSoftwareKeyboardMinimumHeight
    }

    /// UIKit's responder replacement posts a full hide cycle (498→0→498,
    /// will-hide AND did-hide) in the middle of a live editing session.
    /// Applying that zero synchronously flips `editorUIMode` back to normal
    /// and remounts the entire normal/editing branch — the owner contract
    /// says a keyboard notification can never end edit mode. While the
    /// session is alive and no explicit hide is pending, the measured
    /// collapse is therefore HELD for `keyboardCollapseSettleNanoseconds`;
    /// a keyboard that stays away past the window still zeroes the height,
    /// so owner 667's recovery (hidden keyboard → normal layout) survives,
    /// one settle window later. An explicit Hide and the hardware-keyboard
    /// route keep today's immediate zeroing.
    static let keyboardCollapseSettleNanoseconds: UInt64 = 1_000_000_000

    static func defersKeyboardCollapse(
        hasEditingSession: Bool,
        hasPendingExplicitKeyboardHide: Bool,
        isHardwareKeyboardActive: Bool
    ) -> Bool {
        hasEditingSession
            && !hasPendingExplicitKeyboardHide
            && !isHardwareKeyboardActive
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
        isSoftwareKeyboardPresented: Bool,
        isHardwareKeyboardActive: Bool = false
    ) -> EditorUIMode? {
        resolve(
            baseMode: baseMode,
            isEditingOrRetaining: editorMode.isEditing
                || keyboardFocus != .none
                || routesTextNavigation,
            isSoftwareKeyboardPresented: isSoftwareKeyboardPresented,
            isHardwareKeyboardActive: isHardwareKeyboardActive
        )
    }

    /// Owner 667: the *editing* variants describe a layout that only exists
    /// while the software keyboard occupies the bottom of the screen — the
    /// edit-mode frame layout literally refuses to build below
    /// `presentedSoftwareKeyboardMinimumHeight`. So the mode requires the
    /// keyboard too, in the SAME evaluation that builds those frames.
    ///
    /// `isSoftwareKeyboardPresented` is deliberately NOT defaulted: a caller
    /// that forgets it is exactly how the keyboard and the layout drifted apart.
    ///
    /// This does not hide the keyboard — the "explicit hide only" contract is
    /// untouched. It only guarantees that once the keyboard IS gone, the layout
    /// comes back, without asking any editing-session flag for permission.
    static func resolve(
        baseMode: EditorWidgetLayoutMode,
        isEditingOrRetaining: Bool,
        isSoftwareKeyboardPresented: Bool,
        isHardwareKeyboardActive: Bool = false
    ) -> EditorUIMode? {
        let usesEditingLayout = isEditingOrRetaining
            && isSoftwareKeyboardPresented
            && !isHardwareKeyboardActive
        switch baseMode {
        case .padLandscape:
            return usesEditingLayout ? .landscapeEditing : .landscapeNormal
        case .padPortraitIntegrated:
            return usesEditingLayout ? .portraitEditing : .portraitNormal
        case .phonePortrait, .keyboardFocused:
            return nil
        }
    }

    /// The `is_keyboard_visible_during_editing` presentation flag.
    ///
    /// Owner 667: this used to be measured independently of `layout_mode`, so
    /// the pair could report "keyboard editing layout, no keyboard". They are
    /// now ONE value wherever an `EditorUIMode` exists (pad landscape / pad
    /// portrait-integrated): the mode already proves the keyboard is up, so the
    /// flag just reads it back. The mismatched combination is unrepresentable.
    /// Surfaces with no resolved mode (phone / keyboard-focused) keep the
    /// measured fallback.
    static func isSoftwareKeyboardVisibleDuringEditing(
        editorUIMode: EditorUIMode?,
        isSoftwareKeyboardPresented: Bool,
        hasKeyboardNavigationContext: Bool
    ) -> Bool {
        guard let editorUIMode else {
            return isSoftwareKeyboardPresented && hasKeyboardNavigationContext
        }
        // Owner 667: the editing layout PROVES a keyboard — it cannot be built
        // below `presentedSoftwareKeyboardMinimumHeight` — so the pair
        // "editing layout, no keyboard" stays unrepresentable.
        if editorUIMode.isEditing { return true }
        // Owner 668 ("편집이 안 됨"): a NON-editing layout does not prove the
        // absence of a keyboard. The layout lags the keyboard by a rise/fall
        // animation, and the editing session deliberately survives an explicit
        // hide, so the device log showed a live session with a real keyboard
        // reporting `is_keyboard_visible_during_editing == false`. That value
        // is what `TimelineEditingAvailabilityPolicy` reads as
        // `preservesSoftwareKeyboardEditingSession`, so the editor was being
        // dismissed out from under a keyboard that was on screen. The
        // measurement is the authority in this direction.
        return isSoftwareKeyboardPresented && hasKeyboardNavigationContext
    }
}
