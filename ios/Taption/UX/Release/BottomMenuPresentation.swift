import CoreGraphics
import SwiftUI

enum BottomMenuItemID: String, CaseIterable, Equatable {
    case openFiles
    case openVideo
    case openProject
    case stt
    case voice
    case style
    case settings
    case save
    case fcpxml
    case luma
    case help
    case exit
}

enum BottomMenuItemPresentation {
    static let selectedTextHex = "#FF0AA8"
    static let normalTextHex = "#F5F7FA"
    static let disabledTextOpacity: CGFloat = 0.30
    static let enabledTextOpacity: CGFloat = 0.96
    static let loweredTextOffsetY: CGFloat = 2
    static let exitChromePolicy = "neutral"
    static let exitButtonRole: ButtonRole? = nil

    static func exitBackgroundColor(whiteModeEnabled: Bool) -> Color {
        whiteModeEnabled
            ? Color(red: 0.110, green: 0.145, blue: 0.214).opacity(0.06)
            : Color.white.opacity(0.05)
    }

    static func exitBorderColor(whiteModeEnabled: Bool) -> Color {
        whiteModeEnabled
            ? Color(red: 0.110, green: 0.145, blue: 0.214).opacity(0.12)
            : Color.white.opacity(0.10)
    }

    static func selectedColor(whiteModeEnabled: Bool) -> Color {
        if whiteModeEnabled {
            return EditorChromePalette(isWhiteModeEnabled: true).accentPrimary
        }
        return SpeakerPalette.color(hex: selectedTextHex)
    }

    static func foregroundHex(isEnabled: Bool, isSelected: Bool, isPressed: Bool = false) -> String {
        guard isEnabled else { return normalTextHex }
        return (isSelected || isPressed) ? selectedTextHex : normalTextHex
    }

    static func foregroundOpacity(isEnabled: Bool) -> CGFloat {
        isEnabled ? enabledTextOpacity : disabledTextOpacity
    }

    static func foregroundColor(
        isEnabled: Bool,
        isSelected: Bool,
        isPressed: Bool = false,
        whiteModeEnabled: Bool
    ) -> Color {
        if isSelected || isPressed {
            return selectedColor(whiteModeEnabled: whiteModeEnabled)
        }
        if whiteModeEnabled {
            return Color(red: 0.110, green: 0.145, blue: 0.214)
        }
        return SpeakerPalette.color(hex: normalTextHex)
    }
}

enum BottomMenuProgressPresentation {
    static let barHeight: CGFloat = 4
    static let textProgressSpacing: CGFloat = 2
    static let minimumVisibleFillFraction: CGFloat = 0.22

    static func visibleFillFraction(_ progressFraction: Double) -> CGFloat {
        guard progressFraction.isFinite else { return minimumVisibleFillFraction }
        return min(1, max(minimumVisibleFillFraction, CGFloat(progressFraction)))
    }
}
